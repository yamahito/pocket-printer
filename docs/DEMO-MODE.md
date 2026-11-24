# Demo mode: proposed scenarios

**Status: a draft, not yet agreed.** These become the acceptance tests once agreed.

## Why

App Review has no MXW01, and someone deciding whether to buy one can't try the app without it. A demo printer lets anyone go through the whole flow, share sheet included, and see on screen exactly what would come out on paper.

## How it would work

- A **simulated MXW01** behind the existing `PrinterTransport` protocol. It answers like a real printer: it connects, reports status, accepts the image data and says it's finished. The tests' `FakePrinter` already replies this way, so most of the work is moving a version of it into the package where the app can use it.
- **Virtual paper**: when the demo printer "prints", a paper strip on screen shows the exact 1-bit rows the app sent, scrolling out as they're sent.
- It's an ordinary feature in release builds, not a hidden one, so it doesn't break Apple's no-hidden-features rule (2.3.1).
- The Bluetooth permission prompt only appears the first time the app looks for a real printer, so the demo can run without it.

## Scenarios

**Finding the demo**

1. *Given no printers are saved, when I open Printers, then I see "Try Without a Printer" alongside the search for nearby printers.*
2. *Given I tap Try Without a Printer, then a printer called "Demo Printer" is saved, made active, and marked as a demo in the list.*
3. *Given only the demo printer is saved, then the app hasn't asked for Bluetooth permission.*

**Printing to it**

4. *Given the demo printer is active, when I print a photo in the app, then the status goes through connecting, sending and done as with a real printer, and virtual paper shows the same picture as the preview.*
5. *Given the demo printer is active, when I share a photo to Pocket Printer and tap Print, then the sheet shows the virtual paper and stays open until I tap Done.* (A real print closes the sheet by itself a second after finishing, which wouldn't leave time to look.)
6. *Given the demo printer is active, when I print a PDF, then the virtual paper shows its first page at full width, the same as on a real printer.*
7. *Given the demo printer, when I tap Identify, then the virtual paper shows the strip with its name.*

**Living alongside real printers**

8. *Given the demo printer and a real printer are saved, when I make the real one active, then printing goes to the real printer and nothing appears on virtual paper.*
9. *Given the demo printer is saved, when I remove it, then it's gone from the list and Try Without a Printer is offered again once no printers are left.*

**Vision Pro**

10. *Given the app on Vision Pro, scenarios 1 to 9 hold there too* (checked in the visionOS simulator).

## Questions to settle

- Should the virtual paper show darkness? A real print gets paler or darker; the preview doesn't show this. Shading the virtual paper a little would make the slider visibly do something.
- Should the demo printer act out problems (out of paper, low battery), so the reviewer sees the error messages? It would be useful, but it's more than this needs.
- Could the UI tests use the demo printer instead of the test-only `DemoTransport` in `PocketPrinter/DemoPrinters.swift`, so they test what people actually get?
