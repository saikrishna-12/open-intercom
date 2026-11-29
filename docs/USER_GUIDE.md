# NearTalk user guide

NearTalk is an independent local walkie-talkie style app. It is not affiliated with Intercom, Inc.

## Before you start

- Charge phones and enable **Developer options → USB debugging** only if you are installing from a PC.
- Use a **portable hotspot** or shared Wi‑Fi. Every participant must be on that network.
- Some hotspots block phone-to-phone traffic (**AP / client isolation**). If QR/IP join fails, check hotspot settings or try another hotspot.

## Create a room (host)

1. Open **NearTalk**.
2. Enter your name.
3. Confirm **This phone Wi‑Fi IP** is shown (tap refresh if needed).
4. Tap **Create room (become host)**.
5. Allow **microphone** when prompted.
6. Show the **QR code** to guests, or share the host IP (`Copy IP` / `Copy invite`).

The host phone keeps the room open. If the host leaves (**End room**), everyone is disconnected.

## Join a room (guest)

### Scan QR

1. Enter your name.
2. Tap **Scan QR to join**.
3. Allow **camera**, point at the host QR.
4. Allow **microphone** when joining voice.

### Join with IP

1. Enter the host IP (for example `192.168.43.1`).
2. Tap **Join with IP**.
3. While joining, tap **Cancel** next to the IP field to abort.

## Talking

### Full duplex

- Like a phone call: speak and listen at the same time.
- Use **Mute myself** when you do not want to transmit.

### Push to talk (PTT)

- Only the **host** can switch the room to PTT.
- Hold **Hold to talk** to transmit; release to listen only.
- Mute still forces your mic off.

### Status

- App bar chip: **Audio…** while starting, **Live** when connected, **Disconnected** if the link drops.
- Participant rows show Host / Muted / Talking when known.

## Mic calibration

Open **Mic calibration** from the home screen or from inside a room.

1. Pick **Quiet room**, **Normal**, or **Noisy area**, or  
2. Tap **Run calibration**: stay silent ~2s, then speak ~3s.

Optional toggles:

- Echo cancellation  
- Noise suppression  
- Auto gain control  
- High-pass filter (cuts rumble / wind)

Profiles are saved on the device and applied to live WebRTC audio.

## Voice commands

In a room, tap **Voice command**, wait for **Listening…**, then say one of:

| Say | What happens |
|-----|----------------|
| Mute my mic | Your mic off |
| Unmute my mic | Your mic on |
| Switch to full duplex | Host changes room mode |
| Switch to walkie-talkie | Host enables PTT |
| Leave room | Guest leaves |
| End room | Host closes the room |
| Show help | Opens the help screen |

Speak clearly and close to the phone. Recognition uses on-device speech APIs when available.

## Help in the app

Tap **Help** (home app bar, help chip, or room app bar) for the same guidance offline.

## Troubleshooting

| Problem | What to try |
|---------|-------------|
| No Wi‑Fi IP | Connect to hotspot, then refresh IP |
| Cannot join | Same network; disable AP isolation; verify IP/QR |
| Joined but no voice | Mic permission; wait for **Live**; reopen app on both phones |
| Echo / noise | Mic calibration → **Noisy**; prefer PTT outdoors; use earbuds |
| Voice command ignored | Tap **Voice command** again; use phrases from the table |
| Samsung/Nokia install | `adb devices` must list the phone; unlock and allow USB debugging |

## Privacy notes

- Audio stays on the local network via the host phone; no cloud media server is used in the current design.
- Voice commands are processed with the device speech recognizer (prefer on-device when the OS supports it).
- Do not use on networks you do not trust if room access is open (no password yet).
