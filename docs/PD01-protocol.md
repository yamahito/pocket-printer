# PD01 protocol notes

What the app sends to a PD01, and how sure we are. Nothing here is confirmed on our own printer yet, except that it connects, advertises itself as `PD01`, and doesn't answer MXW01 commands (2026-11-25).

**Sources:** [yeicor/pd01printer](https://github.com/yeicor/pd01printer) (MIT), [rhnvrm/catprinter](https://github.com/rhnvrm/catprinter) (facts only; no licence found), and [velikodniy/meowprint's notes](https://github.com/velikodniy/meowprint) (MIT). meowprint warns that printers named PD01 come in variants with different job formats.

- Service `AE30`: commands **and** rows go to `AE01`, replies come from `AE02`. `AE03` isn't used.
- Frame: `51 78 <id> 00 <len lo> <len hi> <payload…> <crc8(payload)> FF`, with the MXW01's CRC. It is a byte stream: a frame may span several writes.
- Rows are 48 bytes, leftmost pixel in bit 0, black = 1, as on the MXW01.

## What we send

1. `A3 00` (state), then wait for an `A3` reply. **Nothing else is sent without one.**
2. `A4 32` (quality), `AF` energy, `BE 01` (mode), `A6` lattice start.
3. One `A2` per row, 15 ms apart, stopping while the printer asks us to pause.
4. `BD 19` (speed 25), `A1 30 00` twice (feed 96 rows), `A6` lattice end, `A3 00`.
5. Wait for an `A3` reply, then 2 s before letting go: no "finished" message is known.

## Where sources disagree, or we're guessing

| | Choice |
|---|---|
| Energy byte order | Little-endian, from meowprint's capture. The PD01 projects send high byte first, but their usual value `FFFF` hides the difference |
| Energy scale | Darkness × 245, so 100 is 24500. The PD01 projects use `FFFF`; we start lower to spare the head. **To be calibrated** |
| `BD` | Speed, per meowprint. The PD01 projects call it feed and send 1–25 |
| Flow control | `AE`: `10` = pause, `00` = carry on. Low bits may mean no paper (`01`), overheated (`04`), low battery (`08`); they are only believed once the printer has stayed paused for 30 s |
| `A3` reply | Layout unknown, so it isn't interpreted |

## To record from our printer

The whole console log of a normal print, one with no paper, and how long the paper moves after the last row.
