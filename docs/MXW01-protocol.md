# MXW01 protocol notes

What the app relies on, where each fact comes from, and how sure we are.

**Sources:**
- **PROTOCOL.md** in [dave9123/MXW01-catprinter](https://github.com/dave9123/MXW01-catprinter). Its author calls it "questionably-accurate".
- **The reference code** in the same repo (`catprinter/cmds.py` and `ble.py`), which is known to print.

The code wins wherever the two disagree.

**Confidence:**
- ✅ Confirmed on the real printer.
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

When no printer is remembered, the app scans for an advertised name containing `MXW01` (or starting `PD01`), or for either service UUID. Other models advertise the same services, so the name decides the model. When one is remembered, it reconnects to that peripheral by its identifier.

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
| `A2` | Set intensity | `[level]`, default `0x5D`. ✅ Tested: 20 prints pale grey and 100 solid black; 0 and 255 both look solid black. ❓ Other values are untested. The app keeps to 1–100, as CatPrinterBLE caps it at 100 | None 📗 |
| `A1` | Get status | `[00]` | `A1` status 📗 |
| `A9` | Print request | `[lines lo, lines hi, 30, mode]` | `A9`, where payload[0] = `00` means accepted 📗 |
| `AD` | Flush (end of data) | `[00]` | None 📗 |
| `AA` | (notification only) | | The print has physically finished ✅. The real printer has sent the payloads `00 BC BC` and `00 2A 2A`, which mean nothing known ❓ |

The 1-bit mode byte is **`00`** in the reference code 📗. PROTOCOL.md's table says `01`. Greyscale is **`02`** ✅.

Also documented but not used: `AB` battery, `B1` version, `B0` print type, `A7` query count, and `AC` cancel 📙. The meaning of `A3`, `AE`, `B2` and `B3` is unknown ❓.

### Example frames (tested)

```
Set intensity 0x5D   22 21 A2 00 01 00 5D 94 FF
Get status           22 21 A1 00 01 00 00 00 FF
Print 100 lines      22 21 A9 00 04 00 64 00 30 00 F4 FF
Flush                22 21 AD 00 01 00 00 00 FF
```

## Status reply (`A1`)

✅ Recorded from a real MXW01 on 2026-11-20. The payload is **10 bytes**:

```
payload byte:   0  1  2  3  4  5  6  7  8  9
paper in:      00 00 00 56 0D 00 00 00 B2 00
paper out:     00 00 00 56 0F 00 01 01 3F 0C
```

| Payload byte | Meaning |
|---|---|
| 0 | State: `0` = standby ✅. It was `5` just after switching on, when the printer refused a print request with `01` ✅. It was `1` in a status reply during a print, as PROTOCOL.md says ✅. The app waits for `0` before printing |
| 3 | Battery level, as a percentage (`56` = 86%). It changed to `58` (88%) in a later session, so it does track the battery ✅ |
| 4 | Temperature: 13–14 when idle, rising to 19 straight after an 800-row print ✅ (not used yet) |
| 6 | `0` = OK, otherwise an error ✅ |
| 7 | Error code: `1` = no paper ✅. From PROTOCOL.md: `9` = no paper, `4` = overheated, `8` = low battery 📙 |
| 8–9 | Unknown. They change between replies ❓ |

PROTOCOL.md puts the flag at payload byte 12 and the error at 13. Those positions turn out to count from the start of the **whole packet**, which has a 6-byte header. The reference code reads payload byte 12, so on this firmware it never sees an error.

The reply ends with `00`, not `FF`.

After `AA` (print complete), and sometimes after `A9`, the printer also sends an `A1` status reply that nobody asked for. ✅ The app discards any stale reply before asking for status, so this does no harm.

If a reply is too short to hold the error flag, the app carries on printing, as the reference code does. If the printer reports a problem, the app sends no image data.

## Print sequence

1. Connect, find the service and the three characteristics, and turn on notifications from `AE02`.
2. Send `A2` (intensity), then wait 100 ms.
3. Send `A1`, then wait up to 7 s for the status reply. Stop if the printer reports a problem. If the state isn't `0` (standby), ask again every 0.5 s, for up to 10 s.
4. Send `A9` with the line count, then wait up to 7 s. Stop unless the reply is `00`.
5. Send the image to `AE03` in writes of at most 48 bytes (one row), 15 ms apart, and smaller if the link needs it. ✅ The real printer allows **20 bytes per write** straight after connecting, and **182** once setup has finished. The app asks CoreBluetooth for the maximum just before sending, and splits rows if they don't fit. Before each write, it also waits for CoreBluetooth's write-ready signal.
6. Send `AD`, then wait 100 ms.
7. Wait for `AA`. The time allowed is 15 s plus one second per 15 lines. If `AA` never arrives, the job is reported as "sent, not confirmed" rather than failed.

## Image rows

- 384 pixels wide, which is 48 bytes per row, sent top row first. 📗
- Black = `1`, white = `0`. 📗
- **The leftmost pixel of each group of eight is bit 0 (the least significant bit).** 📗
- Images shorter than 90 rows are padded with white to 4320 bytes. The line count sent in `A9` includes the padding. 📗
- ✅ **Orientation:** send the top row first, with no rotation, and the print comes out upright and not mirrored. The reference code rotates the image 180° by default; we don't.

## Greyscale (tried, not used)

Mode `02` works, but real 1-bit printing looked clearly better, so the app doesn't use it. Tried on a real MXW01 on 2026-11-24. The code is in the git history: `46b13b1` (greyscale jobs and test strip), `1fec657` (three-way comparison strip) and `1c86a2a` (separate comparison prints).

- **Format:** 4 bits per pixel, 192 bytes per row, white = `0`, black = `15`, the left pixel of each pair in the **high** half of the byte. ✅ It comes from CatPrinterBLE. [bleh](https://github.com/igna503/bleh) uses the same format, but parts of it are ported from CatPrinterBLE, so it isn't independent confirmation.
- **Sending:** two 96-byte writes per row, 15 ms apart, printed a whole strip in order. ✅ Other paces weren't tried ❓
- **Shades are far from even.** Roughly, from one photo of a strip at darkness 100: 0–5 print nothing visible, 6 is barely there, 7–10 are nearly the same pale grey, 11–13 darken steeply, and 14–15 are dark.
- **Darkness drifts.** The same shade printed darker further down each strip, probably as the head warmed up ❓
- **Full rows print paler.** In a picture, the same shade got suddenly paler on the rows where more of the width was printing. The likely cause is the head sharing limited power across a row, which pre-heating wouldn't fix ❓
- **Fine detail is weak:** lines 1 pixel wide and 4 pixels apart, and scattered 1-bit dots sent as shade 15, nearly vanished.
- **Result:** at darkness 93, dithering between 0, 12 and 15 lost the sky, the floor and solid black. The same picture in 1-bit showed all of them, and looked the same in the first and last of four prints. Darkness 60 was too faint for greyscale.

## Busy and unavailable

While another device is connected, the MXW01 doesn't advertise, and connecting to it by its identifier doesn't complete. The app treats an 8-second connect timeout as **unavailable**: the printer is either switched off or in use elsewhere, and from Bluetooth alone these look the same. It retries 5 times, 3 seconds apart, and then says which of the two it might be.

## 1-bit styles on paper

✅ Printed on a real MXW01 on 2026-11-27, at darkness 93, using the comparison picture: Photo, Crisp, Pattern, Text, then Photo again, then brightness +25 and contrast +25.

- All four styles kept the sky, the floor and solid black. Crisp gave the cleanest light areas and was the user's favourite. Pattern's regular texture shows clearly. Text keeps only the darkest shapes, as expected.
- The first and fifth prints (both Photo) looked the same, so the comparison isn't skewed by where a print falls in the run.
- Brightness +25 visibly lightened the mid-tones, and contrast +25 visibly separated the lights from the darks.
