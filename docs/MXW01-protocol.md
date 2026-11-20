# MXW01 protocol notes

What the app relies on, where each fact comes from, and how sure we are.

**Sources:**
- **PROTOCOL.md** in [dave9123/MXW01-catprinter](https://github.com/dave9123/MXW01-catprinter). Its author calls it "questionably-accurate".
- **The reference code** in the same repo (`catprinter/cmds.py` and `ble.py`), which is known to print.

The code wins wherever the two disagree.

**Confidence:**
- ✅ Confirmed by a print on the real printer.
- 📗 Taken from the working reference code.
- 📙 From PROTOCOL.md only.
- ❓ Unknown.

## Bluetooth LE

| | UUID | Use |
|---|---|---|
| Service | `AE30` (some Macs see `AF30`) | Both are accepted 📗 |
| `AE01` | Control | Commands, written without response 📗 |
| `AE02` | Notify | Replies from the printer 📗 |
| `AE03` | Data | Image rows, written without response 📗 |

When no printer is remembered, the app scans for an advertised name containing `MXW01`, or for either service UUID. When one is remembered, it reconnects to that peripheral by its identifier.

## Command frame (to `AE01`)

```
22 21  <id>  00  <len lo> <len hi>  <payload…>  <crc8(payload)>  FF
```

- The length counts the payload only, and is little-endian. 📗
- **CRC-8**: polynomial `0x07`, initial value `0x00`, not reflected, no final XOR (CRC-8/SMBUS). The check value for `"123456789"` is `0xF4`. The reference code labels it "Dallas/Maxim", but its table is this one. 📗
- The CRC covers the payload only. 📗

## Notification frame (from `AE02`)

```
22 21  <id>  <unknown>  <len lo> <len hi>  <payload…>  …
```

The app doesn't check a CRC on notifications. 📗

## Commands

| ID | Name | Payload | Reply |
|---|---|---|---|
| `A2` | Set intensity | `[level]`, default `0x5D` | None 📗 |
| `A1` | Get status | `[00]` | `A1` status 📗 |
| `A9` | Print request | `[lines lo, lines hi, 30, mode]` | `A9`, where payload[0] = `00` means accepted 📗 |
| `AD` | Flush (end of data) | `[00]` | None 📗 |
| `AA` | (notification only) | | The print has physically finished 📗 |

The 1-bit mode byte is **`00`** in the reference code 📗. PROTOCOL.md's table says `01`.

Also documented but not used: `AB` battery, `B1` version, `B0` print type, `A7` query count, and `AC` cancel 📙. The meaning of `A3`, `AE`, `B2` and `B3` is unknown ❓.

### Example frames (tested)

```
Set intensity 0x5D   22 21 A2 00 01 00 5D 94 FF
Get status           22 21 A1 00 01 00 00 00 FF
Print 100 lines      22 21 A9 00 04 00 64 00 30 00 F4 FF
Flush                22 21 AD 00 01 00 00 00 FF
```

## Status reply (`A1`)

Positions count from the start of the payload. Add 6 for positions in the whole packet.

| Payload byte | Meaning |
|---|---|
| 6 | State (0 = standby, 1 = printing) 📙 |
| 9 | Battery level 📗 |
| 10 | Temperature 📙 (not used) |
| 12 | `0` = OK, otherwise an error 📗 |
| 13 | Error code, present only when byte 12 is not zero: `1` or `9` = no paper, `4` = overheated, `8` = low battery 📙 |

The reference code doesn't stop the job on a status error. This app does: it sends no image data if the printer reports a problem.

## Print sequence

1. Connect, find the service and the three characteristics, and turn on notifications from `AE02`.
2. Send `A2` (intensity), then wait 100 ms.
3. Send `A1`, then wait up to 7 s for the status reply. Stop if the printer reports a problem.
4. Send `A9` with the line count, then wait up to 7 s. Stop unless the reply is `00`.
5. Send the image to `AE03`, one 48-byte row per write, 15 ms apart. The app also waits for CoreBluetooth's write-ready signal before each write.
6. Send `AD`, then wait 100 ms.
7. Wait for `AA`. The time allowed is 15 s plus one second per 15 lines. If `AA` never arrives, the job is reported as "sent, not confirmed" rather than failed.

## Image rows

- 384 pixels wide, which is 48 bytes per row, sent top row first. 📗
- Black = `1`, white = `0`. 📗
- **The leftmost pixel of each group of eight is bit 0 (the least significant bit).** 📗
- Images shorter than 90 rows are padded with white to 4320 bytes. The line count sent in `A9` includes the padding. 📗
- ❓ **Orientation:** by default the reference code rotates the image 180° before packing. The step 1 test pattern is sent *without* rotation, so the first real print will show which way the printer feeds.

## Busy and unavailable

While another device is connected, the MXW01 doesn't advertise, and connecting to it by its identifier doesn't complete. The app treats an 8-second connect timeout as **unavailable**: the printer is either switched off or in use elsewhere, and from Bluetooth alone these look the same. It retries 5 times, 3 seconds apart, and then says which of the two it might be.
