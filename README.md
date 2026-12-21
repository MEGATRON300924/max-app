# MAX AI — Native Flutter Mobile App

The mobile application is being restored and developed as a **native Flutter app** in this repository. It is not a WebView wrapper.

## Project boundaries

- App repository: `MEGATRON300924/max-app`
- Flutter implementation branch: `feat/flutter-max-chat-mobile-parity`
- Flutter application: repository root (`lib/`, `assets/`, `pubspec.yaml`)
- MAX Chat visual reference: `MEGATRON300924/max-chat` (read-only)
- Existing MAX Auth and MAX Backend services are reused. This app does not create a second identity provider or AI backend.
- The React Native migration under `mobile/` is not the target for this Flutter deliverable.

## Android identity and authentication

| Setting | Value |
|---|---|
| Android application ID | `ng.name.maxai.max_chat` |
| OAuth flow | Authorization Code + PKCE |
| MAX Auth public client ID | `max_client_MK-upBUW5g5FTqiI` |
| Flutter redirect URI | `ng.name.maxai.maxchat:/oauthredirect` |

The client ID is public and is not a client secret. The Flutter redirect URI must be validated against the registered MAX Auth client before production sign-in is considered verified. Never embed a client secret in the app.

## Architecture

- `lib/services/auth_service.dart`: MAX Auth PKCE, secure token storage, refresh and revocation.
- `lib/services/max_api.dart`: authenticated MAX Backend conversation, profile and subscription APIs.
- `lib/screens/chat_screen.dart`: guest and authenticated chat experience.
- `lib/screens/max_shell.dart`: authenticated Home, conditional Schools, MAX Code and Settings navigation.
- `lib/widgets/chat_welcome_view.dart`: animated MAX orb, rotating welcome prompts and their SVG icons.
- `lib/widgets/max_composer.dart`: native chat composer and attachment/voice controls.
- `lib/widgets/chat_drawer.dart`: conversation sidebar and account actions.

## Build and verification

Requirements: Flutter stable, Dart SDK compatible with `pubspec.yaml`, Android SDK and JDK 17.

From the repository root:

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

## Visual parity principles

- Use the actual MAX Chat assets and SVG artwork; do not redraw or substitute assets when the canonical asset is available.
- Preserve the original MAX orb video, welcome prompt copy, animation timing and typography.
- Guest users enter directly into chat. Guest navigation is separate from authenticated navigation.
- Authenticated navigation is Home, conditional MAX AI for Schools, MAX Code and Settings.
- Schools is hidden unless MAX Auth explicitly confirms an eligible school plan or organisation membership.
- Never claim a visual or integration gate has passed without CI and device verification.
