# Max AI — Native Android

This repository contains the standalone Flutter application **Max AI**. It is a native Android client, not a WebView wrapper.

## Project boundaries

- App repository: `MEGATRON300924/max-app`
- Reference implementation: `MEGATRON300924/max-chat`
- The native app is developed on `feat/max-ai-flutter-native`.
- The `max-chat` repository is reference-only for this work and must not be modified by this project.
- Existing MAX Auth, MAX Backend and MAX service routes are reused. This app does not create a second account or AI backend.

## Android and OAuth identity

| Setting | Value |
|---|---|
| Display name | Max AI |
| Android application ID | `ng.name.maxai.max_chat` |
| OAuth redirect URI | `ng.name.maxai.maxchat:/oauthredirect` |
| OAuth flow | Authorization Code + PKCE |
| Native public client ID | `max_client_MK-upBUW5g5FTqiI` |

The client ID is public and is not a client secret. The redirect URI must be registered exactly on this separate Android public client in MAX Auth. Do not reuse the webchat client or change its web redirect.

Requested scopes: `openid`, `profile`, `email`, `offline_access`, `profile:read`, `email:read`, `account:read`, `identity:read`, and `memory:read`. `connected-apps:read` is deliberately not requested until it is granted to the Android public client in MAX Auth; this avoids making sign-in depend on an ungranted permission.

## Architecture

- `lib/config`: environment and service endpoints.
- `lib/models`: typed chat messages and cloud attachment metadata.
- `lib/screens`: route-level Flutter screens.
- `lib/widgets`: isolated conversation drawer, message bubbles/action cards and welcome experience.
- `lib/services/auth_service.dart`: MAX Auth PKCE, secure token storage, single-flight refresh and revocation.
- `lib/services/max_api.dart`: authenticated MAX API boundary, HTTP error handling and SSE parsing.
- `lib/services/chat_response_service.dart`: attachment, vision, generated-file/image and backend-stream response routing.
- `lib/services/attachment_service.dart`: file selection, PDF rendering, image compression and text extraction.
- `lib/services/voice_service.dart`: ElevenLabs response audio playback.
- UI widgets should not construct service URLs or manage raw OAuth tokens.

## Implemented native feature paths

- MAX Auth sign-in, session restoration, refresh-token rotation handling and sign-out.
- MAX Backend conversations, cloud history, temporary no-history sessions and streamed assistant responses.
- Conversation search, rename, delete and share/export.
- Confirmation-gated tool execution and provider authorization links, with connection management handed off to MAX Chat until native OAuth connection scopes/endpoints are available.
- Image understanding, PDF page rendering and supported text/code attachments.
- Signed Cloudinary image uploads linked to saved messages, with cloud attachment previews and a conversation image library.
- Generated images and files with native preview and share/save.
- Native speech-to-text and ElevenLabs response playback.
- MAX Auth profile and AI personalisation profile (read-only with current native OAuth grants).
- MAX Home household overview and family-member display.
- MAX Memory listing (read-only with current native OAuth grants).
- MAX Home actions through the backend orchestrator with explicit confirmation cards.
- Beta Tester Tools visibility for approved accounts.
- Native settings for read-only account/personalisation views, appearance, voice and local notification preferences.

## Build and quality gates

GitHub Actions generates the Android platform, validates the application ID and AppAuth Gradle placeholder, checks the live MAX Auth public client/redirect/scopes, resolves packages, runs static analysis and tests, then builds a release APK. A manual workflow run uploads the APK artifact.

## Build on Windows 11

Install the Flutter stable SDK, Android Studio (including Android SDK + command-line tools), Android SDK platform/build-tools, Git, and Python 3. Accept Android SDK licences with `flutter doctor --android-licenses`, then confirm `flutter doctor -v` reports no Android toolchain errors.

The Android Gradle project is generated from Flutter on the target machine so its Gradle wrapper and Android Gradle Plugin match the installed Flutter stable release. From the extracted repository folder, open PowerShell and run:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\tool\build_android.ps1
```

The script generates the Android platform files, validates the application ID and AppAuth redirect scheme, checks the registered public OAuth client, resolves packages, formats Dart files, generates the launcher icon, runs analysis and tests, then builds the release APK.

Expected APK output:

```text
build\app\outputs\flutter-apk\app-release.apk
```

For manual troubleshooting, run each command separately:

```powershell
flutter create --platforms=android --org ng.name.maxai --project-name max_chat .
python tool/validate_android_project.py
python tool/validate_oauth_client.py
flutter pub get
dart format lib test
dart run flutter_launcher_icons
flutter analyze
flutter test
flutter build apk --release --dart-define=MAX_AI_ANDROID_CLIENT_ID=max_client_MK-upBUW5g5FTqiI
```

## OAuth permissions and integration limits

The native client requests read scopes only. The MAX Auth source reserves `profile:write` for the existing official webchat client, so profile/AI-profile editing is intentionally read-only here. Memory deletion requires `memory:write`, and connected-service status requires `connected-apps:read`; that permission must be granted in the Android client's MAX Auth registration before the screen can load connection status. Native connector connect/disconnect endpoints are not yet exposed for this OAuth client. The app does not bypass these controls or reuse the webchat client ID.

## Explicit integration limits

- MAX Auth Android client registration and real-device OAuth callback still require end-to-end verification.
- Android push notification delivery is not connected. The settings screen stores preferences but does not claim notifications are being delivered.
- The current MAX API does not expose subscription/billing details; the app must not invent a plan or offer a nonfunctional upgrade action.
- The app has not been declared release-ready until CI passes and sign-in, streaming, tool confirmations, image uploads, generated artifacts, voice, MAX Home and Memory are exercised on Android. Conversation history disabled uses temporary backend conversations that are tracked for deletion on new session, sign-out or next launch.
