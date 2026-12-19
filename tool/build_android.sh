#!/usr/bin/env bash
# Linux/macOS equivalent of tool/build_android.ps1
set -euo pipefail
cd "$(dirname "$0")/.."
flutter create --platforms=android --org ng.name.maxai --project-name max_chat .
python3 tool/validate_android_project.py
python3 tool/validate_oauth_client.py
flutter pub get
dart format lib test
dart run flutter_launcher_icons
flutter analyze
flutter test
flutter build apk --release --dart-define=MAX_AI_ANDROID_CLIENT_ID="${MAX_AI_ANDROID_CLIENT_ID:-max_client_MK-upBUW5g5FTqiI}"
echo "APK: $(pwd)/build/app/outputs/flutter-apk/app-release.apk"
