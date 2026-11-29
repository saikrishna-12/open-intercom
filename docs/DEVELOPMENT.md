# Development guide

## Prerequisites

| Tool | Notes |
|------|--------|
| Flutter 3.50+ (stable) | `flutter doctor` should show Android toolchain OK |
| Android SDK | **compileSdk 37** (project sets this in `android/app/build.gradle.kts`) |
| Android Studio | Emulator optional; prefer two physical phones |
| Git | Version control |

```bash
flutter doctor
flutter doctor --android-licenses
```

## Clone / open

```bash
cd "path/to/near-talk"   # or your local folder name
flutter pub get
```

Open the folder in Cursor / VS Code / Android Studio.

## Run on a device

```bash
flutter devices
flutter run -d <device-id>
```

Current device IDs change per USB session; always re-check `flutter devices`.

### Install the same APK on multiple phones

```bash
flutter build apk --debug
adb devices
adb -s <id1> install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s <id2> install -r build/app/outputs/flutter-apk/app-debug.apk
```

Force-stop the old app on each phone before testing a new build if hot restart is not attached.

## Quality checks

```bash
flutter analyze
flutter test
```

Tests cover join-invite parsing, voice-command matching, and a basic home-screen smoke test.

## Project map

```
lib/
  main.dart
  models/          # wire + domain types
  screens/         # UI
  services/        # signaling, WebRTC, speech, prefs
android/           # permissions, compileSdk 37
ios/               # Info.plist usage strings
docs/              # this documentation set
test/              # unit / widget tests
```

## Key packages

| Package | Use |
|---------|-----|
| `flutter_webrtc` | Mic capture, peer connections, audio playback |
| `web_socket_channel` | Guest signaling client |
| `network_info_plus` | Local Wi‑Fi IP for hosting |
| `qr_flutter` / `mobile_scanner` | Invite QR |
| `speech_to_text` | Voice commands + calibration levels |
| `shared_preferences` | Saved audio profile |
| `permission_handler` | Microphone runtime permission |
| `uuid` | Participant / room ids |

## Debugging tips

- **Signaling only:** create/join and confirm participant list before worrying about audio.
- **No Live chip:** check mic permission and logcat for WebRTC/`getUserMedia` errors.
- **Join timeout:** AP isolation on hotspot; confirm guest can ping host IP (if tools allow).
- **Offer race:** guests must send `media_ready` after audio start (already implemented).
- **Gradle / AAR metadata:** keep `compileSdk = 37` when upgrading permission plugins.

## LAN test checklist

1. Hotspot on; both phones joined.
2. Host creates room; IP visible.
3. Guest scans QR or enters IP.
4. Both show **Live**.
5. Full duplex speech both ways.
6. Host switches to PTT; hold-to-talk works.
7. Mute / unmute / voice command mute.
8. Mic calibration → Noisy; confirm settings persist after leaving calibration.

## iOS note

The `ios/` tree is generated. Building for a device requires macOS, Xcode, signing, and local-network + mic + camera entitlements/usage strings (see `ios/Runner/Info.plist`).
