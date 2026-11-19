#!/usr/bin/env python3
"""Validate and configure the generated Android project for MAX Auth."""

from pathlib import Path
import re
import sys

EXPECTED_APPLICATION_ID = "ng.name.maxai.max_chat"
EXPECTED_REDIRECT_SCHEME = "ng.name.maxai.maxchat"
EXPECTED_LABEL = "Max AI"


def fail(message: str) -> None:
    print(f"Android project validation failed: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    candidates = (
        Path("android/app/build.gradle.kts"),
        Path("android/app/build.gradle"),
    )
    gradle_file = next((path for path in candidates if path.is_file()), None)
    if gradle_file is None:
        fail("Flutter did not generate an Android app Gradle file.")

    source = gradle_file.read_text(encoding="utf-8")
    app_id_match = re.search(
        r'applicationId\\s*(?:=\\s*)?["\\']([^"\\']+)["\\']',
        source,
    )
    if app_id_match is None:
        fail("Could not read applicationId from the app Gradle file.")
    if app_id_match.group(1) != EXPECTED_APPLICATION_ID:
        fail(
            f"Expected applicationId {EXPECTED_APPLICATION_ID}, "
            f"found {app_id_match.group(1)}."
        )

    if "appAuthRedirectScheme" not in source:
        if gradle_file.suffix == ".kts":
            placeholder = (
                'manifestPlaceholders["appAuthRedirectScheme"] = '
                f'"{EXPECTED_REDIRECT_SCHEME}"'
            )
        else:
            placeholder = (
                "manifestPlaceholders += [appAuthRedirectScheme: "
                f'"{EXPECTED_REDIRECT_SCHEME}"]'
            )
        source, count = re.subn(
            r"defaultConfig\\s*\\{",
            lambda match: match.group(0) + "\\n        " + placeholder,
            source,
            count=1,
        )
        if count != 1:
            fail("Could not find the defaultConfig block in Gradle.")
        gradle_file.write_text(source, encoding="utf-8")
    elif EXPECTED_REDIRECT_SCHEME not in source:
        fail("AppAuth redirect scheme exists but does not match MAX Auth.")

    if source.count("appAuthRedirectScheme") != 1:
        fail("AppAuth redirect scheme must be declared exactly once.")

    manifest = Path("android/app/src/main/AndroidManifest.xml")
    if not manifest.is_file():
        fail("Flutter did not generate AndroidManifest.xml.")

    manifest_source = manifest.read_text(encoding="utf-8")
    manifest_source, count = re.subn(
        r'android:label="[^"]+"',
        f'android:label="{EXPECTED_LABEL}"',
        manifest_source,
        count=1,
    )
    if count != 1:
        fail("Could not set the Android launcher label.")
    manifest.write_text(manifest_source, encoding="utf-8")

    activity = Path(
        "android/app/src/main/kotlin/ng/name/maxai/max_chat/MainActivity.kt"
    )
    if not activity.is_file():
        fail("MainActivity is missing from the expected Kotlin package path.")

    print("Android application ID, launcher label and AppAuth scheme validated.")


if __name__ == "__main__":
    main()
