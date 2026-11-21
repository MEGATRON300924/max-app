# MAX AI — React Native Android App

The active mobile implementation is being migrated to **React Native + TypeScript** in `mobile/`. It is a real native React Native application, not a WebView wrapper.

## Project boundaries

- App repository: `MEGATRON300924/max-app`
- Active migration branch: `feat/max-ai-react-native`
- React Native application: `mobile/`
- MAX Chat reference repository: `MEGATRON300924/max-chat` (read-only for this migration)
- MAX Home app repository: `MEGATRON300924/max-home-app` (read-only unless a separately coordinated integration is required)
- Existing MAX Auth and MAX Backend services are reused. This app does not create a second account system or AI backend.
- The former Flutter implementation remains in the repository as migration reference until the React Native app has passed its build and feature gates. It is not the active mobile target.

## Confirmed Android identity

| Setting | Value |
|---|---|
| Display name | Max AI |
| Android application ID | `com.maxai.ttfl` |
| Minimum Android version | API 26 / Android 8.0 |
| Compile SDK | API 37 |
| Target SDK | API 36 |
| React Native | 0.88.1 |
| React | 19.3.0 |
| OAuth flow | Authorization Code + PKCE |
| MAX Auth public client ID | `max_client_MK-upBUW5g5FTqiI` |
| New redirect URI | `com.maxai.ttfl:/oauthredirect` |

The client ID is public and is not a client secret. The new redirect URI must be registered and verified in MAX Auth before native sign-in can be considered production-ready. The previous Flutter client registration documented a different redirect URI; do not assume the new URI is already registered.

## Architecture

- `mobile/src/services/authService.ts`: MAX Auth PKCE, secure Keychain/Android Keystore session storage, single-flight refresh and revocation.
- `mobile/src/services/maxApi.ts`: authenticated MAX Backend requests, conversation endpoints and incremental SSE parsing.
- `mobile/src/config/appConfig.ts`: central service endpoints, Android identity, OAuth client and scopes.
- `mobile/src/types`: typed user, conversation, message and backend activity contracts.
- `mobile/App.tsx`: native chat shell, history drawer, profile and settings.
- `mobile/android`: React Native Android host and native integration point.
- `plan.txt`: migration status, agreed decisions, integration gates and next work.

The app must not expose access or refresh tokens to other MAX applications. Cross-app identity will use a verified native service and scoped capability exchange.

## Build on Windows 11

Requirements:

- Node.js 22.13 or newer
- JDK 17
- Android SDK platform 37 and build-tools 37.0.0
- Android NDK 27.1.12297006
- PowerShell 5.1 or newer

From the repository root:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\mobile\tool\build-android.ps1
```

The script installs npm dependencies when needed, reconstructs the Gradle wrapper JAR from the checked-in bootstrap payload, then builds the Android debug APK.

For individual checks, from `mobile/`:

```powershell
npm install
npm run typecheck
npm run lint
npm test -- --runInBand
.\tool\prepare-android.ps1
.\android\gradlew.bat -p .\android app:assembleDebug
```

Expected debug APK:

```text
mobile\android\app\build\outputs\apk\debug\app-debug.apk
```

## Current implementation status

The React Native foundation, secure MAX Auth service, MAX Backend conversation client, initial native chat shell and Android project configuration are in place.

The app is **not release-ready yet**. OAuth redirect registration, dependency installation/lockfile, automated build verification, full MAX Chat visual parity, attachment and artifact handling, ElevenLabs voice, shared MAX identity, MAX Home handoff, hotword, and MAX Notifications remain integration or implementation tasks. Detailed activity labels are driven by real backend SSE events; the app must not invent progress when the backend does not emit those events.

See `plan.txt` for the authoritative implementation checklist and quality gates.
