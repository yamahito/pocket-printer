# PD01 protocol notes

What the app sends to a PD01, and how sure we are. Confirmed on our own printer (2026-11-25): it advertises itself as `PD01`, ignores MXW01 commands, answers `A3`, and printed an Identify strip, a photo and the test pattern at darkness 93 (energy 22785), with nothing visibly missing. The rest is unconfirmed.

**Sources:** [yeicor/pd01printer](https://github.com/yeicor/pd01printer) (MIT), [rhnvrm/catprinter](https://github.com/rhnvrm/catprinter) (facts only; no licence found), and [velikodniy/meowprint's notes](https://github.com/velikodniy/meowprint) (MIT). meowprint warns that printers named PD01 come in variants with different job formats.

- Service `AE30`: commands **and** rows go to `AE01`, replies come from `AE02`. `AE03` isn't used.
- Frame: `51 78 <id> 00 <len lo> <len hi> <payload…> <crc8(payload)> FF`, with the MXW01's CRC. It is a byte stream: a frame may span several writes.
- Rows are 48 bytes, leftmost pixel in bit 0, black = 1, as on the MXW01.

## What we send

1. `A3 00` (state), then wait for an `A3` reply. **Nothing else is sent without one, or if it says there's no paper.**
2. `A4 32` (quality), `AF` energy, `BE 01` (mode), `A6` lattice start.
3. One `A2` per row, 15 ms apart, stopping while the printer asks us to pause.
4. `BD 19` (speed 25), `A1 40 00` (feed 64 rows), `A6` lattice end, `A3 00`.
5. Ask `A3` again every 0.5 s until it stops being busy. If that last reply says no paper, the job fails as out of paper; otherwise wait 2 s before letting go.

## Where sources disagree, or we're guessing

| | Choice |
|---|---|
| Energy byte order | Little-endian, from meowprint's capture. The PD01 projects send high byte first, but their usual value `FFFF` hides the difference |
| Energy scale | Darkness × 245, so 100 is 24500. The PD01 projects use `FFFF`; we start lower to spare the head. **To be calibrated** |
| `BD` | Speed, per meowprint. The PD01 projects call it feed and send 1–25 |
| Flow control | `AE`: `10` = pause, `00` = carry on. Low bits may mean no paper (`01`), overheated (`04`), low battery (`08`); they are only believed once the printer has stayed paused for 30 s |
| Final feed | 64 rows (8 mm). 96 left a long tail; 32 left the last row at the tear edge. Nothing is fed before a print: the blank paper above a picture is what sat between the head and the tear edge after the last tear, so it can only shrink if the printer can pull paper back (`A0` on some cat printers; untried). **To be confirmed on paper** |
| `D3` | Sent by itself while printing: one byte, recorded rising `19 23 28 2D` (photo or pattern) and `19 1E`. Perhaps head temperature in degrees, in steps of 5; ignored |
| `A3` reply | Three bytes. First byte: bit 7 (`80`) = busy, seen straight after every job until it finishes (4–15 replies, 2026-11-27). Bit 0 (`01`) = no paper, seen with the paper taken out (`01 03 E1` before the job, `11 03 E1` at its end, 2026-11-27); the app then says "Out of paper." and, before a job, sends nothing more. `10` may be the same pause as `AE`. The other two bytes vary from reply to reply (`00 D7`, `01 06`, `03 E1`…); meaning unknown, not used |

## Battery

No PD01 source gives a battery level. What we found (searched 2026-11-27):

- [fulda1's cat printer wiki](https://github.com/fulda1/Thermal_Printer/wiki/Cat-printer-protocol) gives the first byte of the `A3` reply as flags: `01` no paper or door open, `02` cover, `04` head hot, `08` low battery, `80` busy. Of the other two bytes it says "bytes 2 and 3 are unknown for me". Its examples are from other cat printers, not a PD01.
- [KapitanOczywisty's notes](https://github.com/KapitanOczywisty/Cat-Printer-Protocol) and [NaitLee's Cat-Printer](https://github.com/NaitLee/Cat-Printer) list no battery command.
- A write-up of the X6h printer reportedly lists `BA` as "battery level", reply format unknown. Not checked: the page didn't load.

So the app shows a PD01's battery only as **Low**, when bit `08` is set in a state reply. That bit hasn't been seen on ours yet. The two unknown bytes (`00 D7`, `01 06`, `03 E1`…) don't look like a percentage or a voltage. To find out whether they follow the battery, record state replies every 30 s while it charges from low, and while it prints a large black block.

## To record from our printer

What happens if the paper runs out part-way through a long print. The share sheet's lines don't appear in Xcode's console for the app, so share-sheet prints need Console.app or the extension's own scheme.
