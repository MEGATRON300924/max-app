#!/usr/bin/env python3
"""Validate and configure the generated Android project for MAX Auth."""

from pathlib import Path
import re
import sys

EXPECTED_APPLICATION_ID = "ng.name.maxai.max_chat"
EXPECTED_REDIRECT_SCHEME = "ng.name.maxai.maxchat"
EXPECTED_LABEL = "Max AI"
EXPECTED_COMPILE_SDK = 36
REQUIRED_PERMISSIONS = (
    "android.permission.INTERNET",
    "android.permission.RECORD_AUDIO",
)


def fail(message: str) -> None:
    print(f"Android project validation failed: {message}", file=sys.stderr)
    raise SystemExit(1)


def configure_compile_sdk(source: str, gradle_file: Path) -> str:
    if gradle_file.suffix == ".kts":
        pattern = re.compile(
            r"(?m)^(\\s*)compileSdk\\s*=\\s*(?:flutter\\.compileSdkVersion|\\d+)\\s*$"
        )
        replacement = rf"\\g<1>compileSdk = {EXPECTED_COMPILE_SDK}"
    else:
        pattern = re.compile(
            r"(?m)^(\\s*)compileSdkVersion\\s+(?:flutter\\.compileSdkVersion|\\d+)\\s*$"
        )
        replacement = rf"\\g<1>compileSdkVersion {EXPECTED_COMPILE_SDK}"

    source, count = pattern.subn(replacement, source, count=1)
    if count != 1:
        fail(
            "Could not set the Android app compile SDK to "
            f"{EXPECTED_COMPILE_SDK} in {gradle_file}."
        )
    return source


def main() -> None:
    candidates = (
        Path("android/app/build.gradle.kts"),
        Path("android/app/build.gradle"),
    )
    gradle_file = next((path for path in candidates if path.is_file()), None)
    if gradle_file is None:
        fail("Flutter did not generate an Android app Gradle file.")

    source = gradle_file.read_text(encoding="utf-8")
    source = configure_compile_sdk(source, gradle_file)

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
    elif EXPECTED_REDIRECT_SCHEME not in source:
        fail("AppAuth redirect scheme exists but does not match MAX Auth.")

    if source.count("appAuthRedirectScheme") != 1:
        fail("AppAuth redirect scheme must be declared exactly once.")

    if gradle_file.suffix == ".kts":
        sdk_is_valid = re.search(
            rf"(?m)^\\s*compileSdk\\s*=\\s*{EXPECTED_COMPILE_SDK}\\s*$",
            source,
        )
    else:
        sdk_is_valid = re.search(
            rf"(?m)^\\s*compileSdkVersion\\s+{EXPECTED_COMPILE_SDK}\\s*$",
            source,
        )
    if sdk_is_valid is None:
        fail(f"Android app compile SDK must be {EXPECTED_COMPILE_SDK}.")
    gradle_file.write_text(source, encoding="utf-8")

    manifest = Path("android/app/src/main/AndroidManifest.xml")
    if not manifest.is_file():
        fail("Flutter did not generate AndroidManifest.xml.")

    manifest_source = manifest.read_text(encoding="utf-8")
    for permission in REQUIRED_PERMISSIONS:
        if permission not in manifest_source:
            permission_tag = (
                f'    <uses-permission android:name="{permission}" />\\n'
            )
            manifest_source, count = re.subn(
                r"(<application\\b)",
                permission_tag + r"\\1",
                manifest_source,
                count=1,
            )
            if count != 1:
                fail(f"Could not add required permission {permission}.")

    application_match = re.search(
        r"<application\\b[^>]*>",
        manifest_source,
        flags=re.DOTALL,
    )
    if application_match is None:
        fail("AndroidManifest.xml has no application element.")

    application_tag = application_match.group(0)
    application_tag, label_count = re.subn(
        r'android:label="[^"]+"',
        f'android:label="{EXPECTED_LABEL}"',
        application_tag,
        count=1,
    )
    if label_count == 0:
        if application_tag.rstrip().endswith("/>"):
            application_tag = (
                application_tag.rstrip()[:-2].rstrip()
                + f' android:label="{EXPECTED_LABEL}" />'
            )
        else:
            application_tag = (
                application_tag[:-1] + f' android:label="{EXPECTED_LABEL}">'
            )

    def add_application_attribute(tag: str, attribute: str) -> str:
        if tag.rstrip().endswith("/>"):
            return tag.rstrip()[:-2].rstrip() + f" {attribute} />"
        return tag[:-1] + f" {attribute}>"

    if "android:allowBackup=" not in application_tag:
        application_tag = add_application_attribute(
            application_tag,
            'android:allowBackup="false"',
        )
    if "android:usesCleartextTraffic=" not in application_tag:
        application_tag = add_application_attribute(
            application_tag,
            'android:usesCleartextTraffic="false"',
        )

    manifest_source = (
        manifest_source[:application_match.start()]
        + application_tag
        + manifest_source[application_match.end():]
    )
    manifest.write_text(manifest_source, encoding="utf-8")

    for permission in REQUIRED_PERMISSIONS:
        if manifest_source.count(permission) != 1:
            fail(f"Android permission {permission} must appear exactly once.")

    if 'android:label="Max AI"' not in application_tag:
        fail("Android launcher label was not set to Max AI.")
    if 'android:allowBackup="false"' not in application_tag:
        fail("Android backup must be disabled for secure token storage.")
    if 'android:usesCleartextTraffic="false"' not in application_tag:
        fail("Cleartext network traffic must remain disabled.")

    activity = Path(
        "android/app/src/main/kotlin/ng/name/maxai/max_chat/MainActivity.kt"
    )
    if not activity.is_file():
        fail("MainActivity is missing from the expected Kotlin package path.")

    print(
        "Android identity, compile SDK 36, AppAuth redirect, "
        "network/microphone permissions, secure backup policy and "
        "launcher label validated."
    )


if __name__ == "__main__":
    main()
