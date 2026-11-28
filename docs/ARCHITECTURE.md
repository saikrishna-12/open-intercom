# OpenIntercom architecture

## Goals

- Multi-device local intercom without internet
- One **host** phone creates the room and relays media
- Guests join with QR or IP
- Full duplex and push-to-talk
- Extensible controls (mute, voice commands, audio profiles)

## High-level design

```
┌─────────────────────────────────────────────────────────┐
│                     Host phone                          │
│  SignalingServer (HTTP/WS :7420)                        │
│  IntercomAudioSession (isHost=true)                     │
│       ▲ PC ◄── track relay ──► PC ▲                     │
└───────┼────────────────────────────┼────────────────────┘
        │ WebRTC + WS                │ WebRTC + WS
┌───────┴──────────┐        ┌────────┴─────────┐
│ Guest A          │        │ Guest B          │
│ SignalingClient  │        │ SignalingClient  │
│ IntercomAudio    │        │ IntercomAudio    │
└──────────────────┘        └──────────────────┘
```

- **Control plane:** JSON messages over WebSocket `ws://<host-ip>:7420/ws`
- **Media plane:** WebRTC peer connections; each guest connects only to the host
- **Host role:** room state + SFU-style track forwarding between guests

## Modules

| Path | Responsibility |
|------|----------------|
| `services/signaling_server.dart` | Bind local HTTP server, upgrade `/ws`, room roster, mode/mute/talking, forward WebRTC signals to host UI |
| `services/signaling_client.dart` | Join host, wait for `welcome`, send/receive signals |
| `services/intercom_audio.dart` | `getUserMedia`, peer connections, offer/answer/ICE, PTT/mute track enable, apply audio profile |
| `services/voice_commands.dart` | `speech_to_text` listen + phrase matching |
| `services/audio_settings_store.dart` | Persist `AudioProfile` in SharedPreferences |
| `models/room_message.dart` | Wire protocol message types |
| `models/join_invite.dart` | QR / share payload parse & encode |
| `screens/*` | UI for home, room, scan, help, calibration |

## Signaling protocol

Messages are JSON objects with a `type` field.

### Room lifecycle

| Type | Direction | Purpose |
|------|-----------|---------|
| `join` | guest → host | `{ id, name }` |
| `welcome` | host → guest | room id, host IP/port, mode, participants, `selfId` |
| `participant_joined` / `participant_left` | broadcast | roster updates |
| `mute` | any → all | `{ id, muted }` |
| `mode_changed` | host → all | `{ mode: full_duplex \| push_to_talk }` |
| `talking` | any → all | UI speaking indicator |
| `media_ready` | guest → host | guest mic/WebRTC stack ready; host may `createOffer` |
| `leave` | guest → host | disconnect |

### WebRTC

| Type | Purpose |
|------|---------|
| `webrtc_offer` | SDP offer `{ fromId, toId, sdp }` |
| `webrtc_answer` | SDP answer |
| `webrtc_ice` | ICE candidate |

Host UI handles guest WebRTC messages via `SignalingServer.onClientSignal`. Guests handle host messages via `SignalingClient.onSignal`.

### Join invite (QR)

JSON example:

```json
{
  "v": 1,
  "app": "openintercom",
  "ip": "192.168.43.1",
  "port": 7420,
  "room": "AB12CD34"
}
```

Also accepts plain `ip:port` and embedded IP in share text.

## Audio behaviour

### Transmit policy

```
if muted → track.enabled = false
else if PTT → track.enabled = pttHeld
else (full duplex) → track.enabled = true
```

### Profiles

`AudioProfile` maps Quiet / Normal / Noisy (plus manual toggles) to WebRTC constraints (`echoCancellation`, `noiseSuppression`, `googHighpassFilter`, etc.). Applied at `getUserMedia` and via `applyConstraints` when settings change.

### Connection timing

Guests send `media_ready` after local audio starts so the host does not send offers before the guest can answer.

## Voice commands

`VoiceCommandService.matchCommand` normalizes transcripts and maps phrases to:

`mute`, `unmute`, `fullDuplex`, `pushToTalk`, `leaveRoom`, `endRoom`, `help`

Mode changes from voice are enforced as **host-only** in the room UI (same as the mode segmented control).

## Platform notes

- Android `usesCleartextTraffic` allows `ws://` on LAN.
- compileSdk **37** (required by current `permission_handler_android`).
- Empty `iceServers` prefers host LAN ICE candidates (works on offline hotspots).
- iOS needs microphone, camera, and local-network usage strings (already in `Info.plist`).

## Testing

```bash
flutter analyze
flutter test
```

Unit coverage includes join-invite parsing and voice-command matching. End-to-end voice still requires two physical devices on one LAN.

## Future work

- Perfect negotiation / safer renegotiation when relaying new tracks
- TURN only if expanding beyond pure LAN
- Room PIN / signaling encryption
- Native Bluetooth headset key events
- mDNS service advertisement instead of manual IP/QR only
