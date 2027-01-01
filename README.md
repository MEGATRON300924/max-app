# MAX AI — Flutter Android App

The active mobile rebuild is **native Flutter** in `lib/`. The React Native implementation in `mobile/` is retained as a migration reference while the Flutter app is brought to full MAX Chat parity.

## Source of truth

- App repository: `MEGATRON300924/max-app`
- Rebuild branch: `feat/flutter-max-chat-native-rebuild`
- Visual and interaction reference: `MEGATRON300924/max-chat`
- Identity provider: MAX Auth at `https://auth.max-ai.name.ng`
- AI and application backend: MAX Backend at `https://ai.max-ai.name.ng/api/v1`
- Android application ID: `com.maxai.ttfl`
- OAuth: Authorization Code + PKCE using the public client `max_client_MK-upBUW5g5FTqiI`
- Redirect URI: `com.maxai.ttfl:/oauthredirect`
- Minimum Android version: API 26

MAX Auth remains the identity and entitlement authority. MAX Backend remains the source of chat, files, projects, school and AI data. The mobile client must never embed provider secrets or expose MAX refresh tokens to other apps.

## Build locally

Requirements: Flutter stable, Android SDK, and JDK 17.

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-fatal-warnings --no-fatal-infos
flutter test
flutter build apk --debug
```

APK: `build/app/outputs/flutter-apk/app-debug.apk`

## Build with Codemagic

1. Connect `MEGATRON300924/max-app` to Codemagic.
2. Select branch `feat/flutter-max-chat-native-rebuild`.
3. Use the repository-root `codemagic.yaml` workflow `max-ai-android-flutter`.
4. Start a build from Codemagic. Push and pull-request triggers are configured for this branch.
5. Download `app-debug.apk` from the Artifacts section.

This workflow produces an internally testable debug APK. It is not a Play Store release build. A release AAB requires a private Android upload keystore configured in Codemagic Code Signing and a separately verified release workflow.

## Parity requirements

The reference is the actual MAX Chat implementation, not a generic chatbot template. The Flutter rebuild must match its mobile behaviour and design across:

- Sidebar, conversation history, search, rename/delete and account controls.
- Header, MAX orb, welcome view and rotating prompt interaction.
- Composer, attachment previews, voice controls, tool actions and send states.
- User/assistant message layout, Markdown, rich blocks, artifacts, loading and error states.
- Light/dark themes, typography, icons, spacing, responsive layout and accessibility.
- MAX Auth sessions, subscription/plan entitlements, MAX Code and Schools access.
- Connected Apps via the MAX Account Center, without exposing third-party credentials to the native app.

A successful build is only a packaging check. Device-level visual, auth, chat, attachment, voice, subscription and navigation tests remain release gates.
