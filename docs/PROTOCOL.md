# Signaling & invite protocol

Default host port: **7420**  
WebSocket path: **`/ws`**  
Transport: cleartext WebSocket on LAN (`ws://`)

All control messages are JSON objects with a string `type` plus type-specific fields.

## Connection

1. Host binds `HttpServer` on `0.0.0.0:7420`.
2. Guest opens `ws://<host-ip>:7420/ws`.
3. Guest sends `join`.
4. Host replies `welcome` and broadcasts `participant_joined` to others.

## Message reference

### `join` (guest → host)

```json
{ "type": "join", "id": "<uuid>", "name": "Alice" }
```

### `welcome` (host → guest)

```json
{
  "type": "welcome",
  "roomId": "AB12CD34",
  "hostIp": "192.168.43.1",
  "port": 7420,
  "mode": "full_duplex",
  "selfId": "<guest-uuid>",
  "participants": [
    { "id": "...", "name": "Host", "isHost": true, "muted": false }
  ]
}
```

`mode` values: `full_duplex` | `push_to_talk`

### `participant_joined` / `participant_left`

```json
{ "type": "participant_joined", "participant": { "id": "...", "name": "Bob", "isHost": false, "muted": false } }
```

```json
{ "type": "participant_left", "id": "<uuid>" }
```

### `mute`

```json
{ "type": "mute", "id": "<uuid>", "muted": true }
```

### `set_mode` (guest → host)

Rejected by server; only the host process may change mode locally and broadcast `mode_changed`.

### `mode_changed` (host → all)

```json
{ "type": "mode_changed", "mode": "push_to_talk" }
```

### `talking`

```json
{ "type": "talking", "id": "<uuid>", "talking": true }
```

### `media_ready` (guest → host)

```json
{ "type": "media_ready", "id": "<guest-uuid>" }
```

Host should start WebRTC offer after this (guest audio stack is up).

### `leave`

```json
{ "type": "leave", "id": "<uuid>" }
```

### `ping` / `pong`

Keepalive helpers.

### `error`

```json
{ "type": "error", "message": "Only the host can change mode" }
```

## WebRTC signaling

### `webrtc_offer` / `webrtc_answer`

```json
{
  "type": "webrtc_offer",
  "fromId": "<sender>",
  "toId": "<receiver>",
  "sdp": { "type": "offer", "sdp": "v=0..." }
}
```

### `webrtc_ice`

```json
{
  "type": "webrtc_ice",
  "fromId": "<sender>",
  "toId": "<receiver>",
  "candidate": {
    "candidate": "candidate:...",
    "sdpMid": "0",
    "sdpMLineIndex": 0
  }
}
```

Routing:

- Guest → host: WebSocket body; server delivers to host UI via `onClientSignal`.
- Host → guest: `SignalingServer.sendTo(clientId, message)`.

## Join invite (QR / clipboard)

Canonical QR payload:

```json
{
  "v": 1,
  "app": "neartalk",
  "ip": "192.168.43.1",
  "port": 7420,
  "room": "AB12CD34"
}
```

Accepted alternatives (parser in `JoinInvite.tryParse`):

- `192.168.43.1`
- `192.168.43.1:7420`
- Share text containing `ip:port`
- URI style `neartalk://join?ip=...&port=...&room=...` (legacy `openintercom://` still parsed)

## Participant object

```json
{
  "id": "uuid",
  "name": "Display name",
  "isHost": false,
  "muted": false
}
```

## Versioning

- Invite field `v` is currently `1`.
- Bump `v` and document migration if breaking invite or message shapes.
