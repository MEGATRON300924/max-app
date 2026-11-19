# Max AI — Native Android

This repository contains the standalone Flutter Android application **Max AI**.

## Architecture

- Native Flutter UI; no WebView wrapper around the chat.
- Uses the existing MAX Auth service for account authentication.
- Uses the existing MAX Backend for authenticated conversations, streaming and tool execution.
- Reuses the native feature implementation from the MAX Chat reference project while keeping this app in its own repository.
- The existing webchat repository is the visual and functional reference and is not modified by this project.

## Android identity

- Display name: Max AI
- Android application ID: `ng.name.maxai.max_chat`
- MAX Auth client: `max_client_MK-upBUW5g5FTqiI`
- OAuth: Authorization Code + PKCE (S256)
- Redirect URI: `ng.name.maxai.maxchat:/oauthredirect`

The redirect URI must be registered exactly on the Max AI public Android client in MAX Auth. Confirm the registered package name and redirect URI match before distributing a build.

## Build

GitHub Actions generates the Android platform, runs Flutter analysis, builds a release APK and uploads it as the `max-ai-android` artifact.

Local commands:

```bash
flutter create --platforms=android --org ng.name.maxai --project-name max_chat .
flutter pub get
flutter analyze
flutter build apk --release --dart-define=MAX_AI_ANDROID_CLIENT_ID=max_client_MK-upBUW5g5FTqiI
```

## Verification status

A source copy and initial Android build pipeline are in progress. A successful CI build is not proof of successful MAX Auth sign-in or physical-device behavior. Verify OAuth, chat streaming, attachments, voice, connectors, memory, MAX Home and background behavior on an Android device before release.
