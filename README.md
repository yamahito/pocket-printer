# Pocket Printer

A personal iPhone and Apple Vision Pro app for printing to an **MXW01 "cat" thermal printer** over Bluetooth LE, eventually straight from the share menu, without saving anything to Photos.

> Personal project, signed with a free Apple developer account. Not for the App Store.

## Status

| Step | What | State |
|---|---|---|
| 1 | Connect and print a test pattern | ✅ Done. Printed on a real MXW01 |
| 2 | Print an image: scale or centre to 384 px, greyscale, dither (Floyd–Steinberg or threshold) | ✅ Done. A photo and a text sheet printed well |
| 3 | Share Extension that passes images to the app through an App Group | Not started |

## What it does

- Prints a photo (from the photo picker) or an image file (from Files). Both only read the image; nothing is saved to Photos.
- Images wider than 384 pixels are scaled down to fit. Narrower ones keep their size and are centred. Anything over 1 metre long is cut off, with a message.
- Two print styles: **Photo** (Floyd–Steinberg dithering) and **Text** (a sharp black-or-white threshold).
- Shows the connection and job status, a preview that matches the print exactly, and a darkness setting.
- Remembers the last printer and reconnects to it when you print.
- Lets go of the printer after 10 seconds idle, or as soon as the app goes to the background, so another device can use it.
- If the printer is off or busy with another device, asks you to switch it on and keeps trying for about 45 seconds. Printing starts by itself once it's found, and you can cancel. If it can't be reached, offers Try Again.
- Reports out of paper, overheating, low battery, Bluetooth off, and dropped connections in plain words.

## Project layout

```
PocketPrinter.xcodeproj      One app target for iPhone and Vision Pro
PocketPrinter/               SwiftUI app (the screen and the app lifecycle)
Packages/MXW01Kit/
  Sources/MXW01Kit/          Protocol, image packing, print job and connection logic
                             No CoreBluetooth here, so it is fully testable on a Mac
  Sources/MXW01Bluetooth/    The CoreBluetooth adapter, a thin layer over MXW01Kit
  Tests/MXW01KitTests/       Tests, including a fake printer that stands in for Bluetooth
docs/MXW01-protocol.md       How the printer protocol works, and what's confirmed
BRIEF.md                     The original brief and ways of working
```

The app talks to the printer through the `PrinterTransport` protocol. The app uses `BluetoothPrinterTransport`, and the tests use `FakePrinter`, which replies as the protocol notes describe and records every byte sent.

## Building and running

You need Xcode 26 with the **iOS** platform installed (**Xcode › Settings › Components**). Install **visionOS** too to run on Vision Pro or its simulator.

1. Open `PocketPrinter.xcodeproj`.
2. Select the **PocketPrinter** target, open **Signing & Capabilities**, and choose your **Personal Team**. If Xcode says the bundle ID is taken, change it to anything unique.
3. Choose your iPhone or Vision Pro as the run destination, then press **⌘R**.
4. On the device, the first time only: trust the developer certificate in **Settings › General › VPN & Device Management**, and turn on **Developer Mode** if asked.

Apps signed with a free account stop opening after 7 days. Run the app from Xcode again to renew it.

## Tests

The tests run on the Mac and don't need a printer:

```bash
cd Packages/MXW01Kit && swift test
```

You can also run them in Xcode: choose the **MXW01Kit** scheme and press **⌘U**.

Tests are named as Given/When/Then scenarios, so the test list reads as the app's behaviour. Development is test-first: each change starts with a failing test.

## Credits

The protocol comes from the reverse-engineering in [dave9123/MXW01-catprinter](https://github.com/dave9123/MXW01-catprinter), a fork of [jeremy46231/MXW01-catprinter](https://github.com/jeremy46231/MXW01-catprinter).
