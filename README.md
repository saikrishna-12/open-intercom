# NearTalk

Local Wi‑Fi **group voice / walkie-talkie** for Android and iOS. Phones on the same hotspot or Wi‑Fi talk in real time — **no internet required**.

One phone hosts a room (signaling + audio relay). Others join by QR code or host IP. Supports full duplex, push-to-talk, mute, mic noise profiles, and on-device voice commands.

> **Name note:** This project is **NearTalk**, an independent open-source hobby app. It is **not** affiliated with, endorsed by, or related to Intercom, Inc. or the Intercom customer-messaging product.

## Features

| Area | What you get |
|------|----------------|
| Rooms | Create / join, QR invite, IP join with cancel |
| Voice | WebRTC audio via host relay, Live status |
| Modes | Full duplex and push-to-talk (host sets mode) |
| Controls | Mute, PTT hold-to-talk, participant list |
| Audio quality | Quiet / Normal / Noisy presets + guided mic calibration |
| Voice commands | Mute, unmute, mode switch, leave/end, help |
| Help | In-app help screen with setup and command list |

## Requirements

- Flutter 3.50+ (stable)
- Android Studio / Android SDK (compileSdk 37)
- Two or more Android phones on the **same** Wi‑Fi/hotspot
- Microphone permission (camera for QR scan)

iOS project files are included; device builds need a Mac + Xcode.

## Quick start

```bash
flutter pub get
flutter devices
flutter run -d <device-id>
```

Or install a debug APK on connected phones:

```bash
flutter build apk --debug
adb -s <device-id> install -r build/app/outputs/flutter-apk/app-debug.apk
```

Accept Android licenses if needed:

```bash
flutter doctor --android-licenses
```

## How to use

1. Connect every phone to the same hotspot/Wi‑Fi (turn off client/AP isolation if join fails).
2. **Host:** open the app → **Create room** → show QR (or share IP).
3. **Guests:** **Scan QR to join** or enter host IP → **Join with IP** (Cancel aborts a stuck join).
4. Allow microphone. Status chip should show **Live**.
5. Talk in **Full duplex**, or switch to **PTT** and hold **Hold to talk**.
6. Optional: **Mic calibration** for less noise; **Voice command** in a room for hands-free control.

More detail: [docs/USER_GUIDE.md](docs/USER_GUIDE.md) · full docs index: [docs/README.md](docs/README.md).

## Voice commands

In a room, tap **Voice command**, then say:

| Phrase | Action |
|--------|--------|
| Mute my mic | Mute your mic |
| Unmute my mic | Unmute your mic |
| Switch to full duplex | Host: open-mic mode |
| Switch to walkie-talkie | Host: push-to-talk |
| Leave room | Guest leaves |
| End room | Host ends the room |
| Show help | Opens help |

Full matching notes: [docs/VOICE_COMMANDS.md](docs/VOICE_COMMANDS.md).

## Project layout

```
lib/
  main.dart                 # App entry
  models/                   # Participants, messages, invites, audio profiles
  screens/                  # Home, room, QR scan, help, mic calibration
  services/                 # Signaling, WebRTC audio, voice commands, settings
docs/
  README.md                 # Docs index
  USER_GUIDE.md             # End-user guide
  VOICE_COMMANDS.md         # Phrase reference
  DEVELOPMENT.md            # Build / run / debug
  ARCHITECTURE.md           # Technical design
  PROTOCOL.md               # WS + QR schemas
```

## Documentation

| Doc | Description |
|-----|-------------|
| [docs/USER_GUIDE.md](docs/USER_GUIDE.md) | How to use the app |
| [docs/VOICE_COMMANDS.md](docs/VOICE_COMMANDS.md) | Voice command phrases |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | Dev setup and testing |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | System design |
| [docs/PROTOCOL.md](docs/PROTOCOL.md) | Signaling protocol |

## Development

```bash
flutter analyze
flutter test
```

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for device install and LAN test checklist.

### Permissions (Android)

- `INTERNET`, Wi‑Fi state — local signaling
- `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS` — voice
- `CAMERA` — QR scan
- `BLUETOOTH` / `BLUETOOTH_CONNECT` — headset routing (when available)

### Stack

- Flutter + Material 3 (`material_ui`)
- WebSocket signaling (host `HttpServer`)
- `flutter_webrtc` for Opus/WebRTC audio
- `qr_flutter` + `mobile_scanner` for invites
- `speech_to_text` for commands and calibration levels
- `shared_preferences` for audio profiles

## Architecture (short)

```
Guest A ──WebRTC──┐
Guest B ──WebRTC──┼── Host (signaling + SFU-style relay)
Guest C ──WebRTC──┘
         ▲
    WebSocket /ws on host:7420
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Roadmap

- Stronger multi-party SFU / renegotiation hardening
- Bluetooth button mapping
- mDNS / Bonjour discovery
- Room passwords and encrypted signaling
- Background / foreground service for long sessions

## License

[MIT](LICENSE) © 2026 saikrishna-12
