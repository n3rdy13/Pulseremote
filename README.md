# Pulse Remote

iPhone remote for the MoTintillic device that normally uses the NanaGoo app.

## How the device works

The device never connects. The phone broadcasts 13 fake 16-bit service UUIDs carrying 26 bytes:

| Bytes | Meaning |
|---|---|
| 0–7 | Device ID `F9 08 49 C9 C1 A8 C1 D1` (from QR binding) |
| 8 | Command = frequency XOR `0x6E` (0 = stop) |
| 9–10 | Check bytes, affine in the command |
| 11–25 | Filler: each byte equals its index |

## Command table

| Command | UUID 5 | UUID 6 | Status |
|---|---|---|---|
| Stop | E76E | 0BE1 | captured |
| F1 | 6E6F | 0BF0 | captured |
| F2 | F56C | 0BC2 | captured |
| F3 | 7C6D | 0BD3 | captured |
| F4 | C36A | 0BA7 | captured |
| F5 | 4A6B | 0BB6 | captured |
| F6 | D168 | 0B84 | calculated |
| F7 | 5869 | 0B95 | captured |
| F8 | AF66 | 0B6D | calculated (bit 3 untested) |
| F9 | 2667 | 0B7C | calculated (bit 3 untested) |

## Features

- **Control:** level dial (drag the ring, tap the middle to start), − and +, quick level chips, and a run timer.
- **Stop bar:** a Stop button pinned to the bottom of every tab.
- **Hold to run:** the device runs only while your finger is on the button.
- **Patterns:** bar-graph previews, ramps, edits that apply while playing, and Surprise mode (random levels and times).
- **Test frequencies 8–15:** send each one, mark it as working or not, and working levels join the dial.
- **Devices:** save more than one device ID and switch between them.
- **Siri and Shortcuts:** "Start Climb in Pulse Remote", "Stop Pulse Remote", and Set Level. Each opens the app first.
- **Auto-stop timer:** with a notification if it runs out while another app is open.

## Leaving the app

iPhones can't send these broadcasts while the app is in the background. The device keeps its last command when you switch apps or lock the phone, and a playing pattern holds its current step until you come back. Turn on Settings › Stop when I leave the app to send Stop as you leave instead.

## Build

Push to `main` or an `upgrades/` branch. GitHub Actions builds `PulseRemote-unsigned.ipa` (Actions tab → latest run → Artifacts). Sign and install it with your developer certificate (Sideloadly, ESign, etc.).
