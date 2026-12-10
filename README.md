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

## Build

Push to `main`. GitHub Actions builds `PulseRemote-unsigned.ipa` (Actions tab → latest run → Artifacts). Sign and install it with your developer certificate (Sideloadly, ESign, etc.).
