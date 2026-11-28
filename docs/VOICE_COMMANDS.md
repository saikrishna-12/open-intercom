# Voice commands reference

Voice control uses on-device speech recognition when the OS supports it (`speech_to_text`).

## How to trigger

1. Join or host a room.
2. Tap **Voice command**.
3. Wait until the UI shows **Listening…**.
4. Say a supported phrase clearly.
5. The app runs the matched action and stops listening.

Recognition language is requested as **`en_US`**. Phrases are matched case-insensitively after punctuation is stripped.

## Supported commands

| Canonical phrase | Also matches (examples) | Action | Who |
|------------------|-------------------------|--------|-----|
| Mute my intercom | “mute”, “mic off”, “microphone off” | Mute local mic | Anyone |
| Unmute my intercom | “unmute”, “mic on”, “open mic” | Unmute local mic | Anyone |
| Switch to full duplex | “full duplex”, “hands free” | Set room to full duplex | **Host only** |
| Switch to walkie-talkie | “walkie”, “push to talk”, “PTT” | Set room to PTT | **Host only** |
| Leave room | “leave”, “disconnect”, “exit room” | Leave room | **Guest** (host is told to say End room) |
| End room | “end room”, “close room”, “stop intercom” | Tear down room | **Host** |
| Show help | “help”, “commands” | Open help screen | Anyone |

Matching logic lives in `VoiceCommandService.matchCommand` (`lib/services/voice_commands.dart`). Prefer updating that function and this table together.

## Tips

- Hold the phone near your mouth; reduce music/TV during recognition.
- If WebRTC and the recognizer fight for the mic, tap **Voice command** again after a second.
- Mode phrases from guests do not change the room; only the host can.
- For a full command list in the product UI, open **Help & voice commands**.

## Related settings

Mic calibration does **not** change which phrases work; it only tunes WebRTC noise/echo constraints used for intercom audio.
