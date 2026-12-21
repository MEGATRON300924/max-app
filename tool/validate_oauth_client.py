#!/usr/bin/env python3
"""Verify the registered public MAX Auth client before building Android."""

import json
import sys
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import urlopen

CLIENT_ID = "max_client_MK-upBUW5g5FTqiI"
REDIRECT_URI = "ng.name.maxai.maxchat:/oauthredirect"
REQUESTED_SCOPES = (
    "openid",
    "profile",
    "email",
    "offline_access",
    "profile:read",
    "email:read",
    "account:read",
    "identity:read",
    "memory:read",
)
TEST_ENDPOINT = "https://auth.max-ai.name.ng/api/v1/oauth/client-tester"


def fail(message: str) -> None:
    print(f"MAX Auth client validation failed: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    query = urlencode(
        {
            "client_id": CLIENT_ID,
            "redirect_uri": REDIRECT_URI,
            "scope": " ".join(REQUESTED_SCOPES),
        }
    )
    try:
        with urlopen(f"{TEST_ENDPOINT}?{query}", timeout=20) as response:
            result = json.loads(response.read().decode("utf-8"))
        if isinstance(result, dict) and isinstance(result.get("data"), dict):
            result = result["data"]
    except (HTTPError, URLError, TimeoutError, json.JSONDecodeError) as error:
        fail(f"Could not verify the registered client: {error}")

    client = result.get("client") or {}
    if client.get("clientId") != CLIENT_ID:
        fail("The client tester returned a different or missing client ID.")
    if client.get("tokenEndpointAuthMethod") != "none":
        fail(
            "The Android client must be registered as a public client "
            "using Authorization Code with PKCE."
        )

    checks = result.get("checks") or []
    failed = [
        f"{check.get('label', check.get('key', 'check'))}: "
        f"{check.get('detail', 'failed')}"
        for check in checks
        if check.get("key") != "branding" and not check.get("ok")
    ]
    if failed or not result.get("valid"):
        fail("; ".join(failed) or "MAX Auth reports that this client is not valid.")

    allowed_scopes = set(result.get("allowedScopes") or [])
    missing_scopes = [
        scope for scope in REQUESTED_SCOPES if scope not in allowed_scopes
    ]
    if missing_scopes:
        fail(f"Scopes are not allowed: {', '.join(missing_scopes)}")

    registered_redirects = result.get("redirectUris") or []
    if REDIRECT_URI not in registered_redirects:
        fail(f"Redirect URI is not registered exactly: {REDIRECT_URI}")

    print(
        "MAX Auth client is active and public; Android redirect URI and "
        "all requested scopes are registered."
    )


if __name__ == "__main__":
    main()
