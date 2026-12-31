# Pocket Printer

An iPhone app for printing to pocket thermal printers over Bluetooth LE, straight from the share sheet, without saving anything to Photos.

Supported printers: **MXW01** and **PD01**.

It ran on Apple Vision Pro too, but Vision Pro is left out of the first App Store release until it can be tested properly. Its settings (the visionOS icon and deployment target) are still in the project.

> Being prepared for the App Store. See [docs/SUBMISSION.md](docs/SUBMISSION.md). The support and privacy pages are in `site/`.

## Status

| Step | What | State |
|---|---|---|
| 1 | Connect and print a test pattern | ✅ Done. Printed on a real MXW01 |
| 2 | Print an image: scale or centre to 384 px, greyscale, dither (Floyd–Steinberg or threshold) | ✅ Done. A photo and a text sheet printed well |
| 3 | Print straight from the share sheet (one image or a PDF's first page) | ✅ Done. Printed from iPhone and Vision Pro |

## What it does

- Prints straight from the share sheet: share one photo, screenshot, image or PDF to **Pocket Printer**, adjust the style and darkness if you like, and tap Print. The sheet closes itself a second after the printer finishes. It can't be swiped away while the image is being sent, and it lets go of the printer as soon as it closes.
- In the app, prints a photo (from the photo picker) or an image or PDF (from Files).
- Nothing is saved to Photos, and no image is stored anywhere. The app and the share sheet share only the darkness, the style, brightness and contrast, the landscape setting and the saved printers, through an App Group.
- PDFs print their first page at the full paper width, and say "Page 1 of N" if there are more.
- Images wider than 384 pixels are scaled down to fit. Narrower ones keep their size and are centred. Anything over 1 metre long is cut off, with a message.
- Turns landscape pictures and PDF pages to run along the paper. **Turn Landscape to Fit** switches this off, and the Rotate button on the preview turns just the current picture.
- Four print styles: **Photo** (Floyd–Steinberg dithering, the default), **Crisp** (Atkinson dithering: cleaner light areas, more solid dark ones), **Pattern** (Bayer dithering, a regular texture) and **Text** (a sharp black-or-white threshold).
- **Brightness** and **Contrast**, from -100 to 100, applied before the picture is turned into dots. Blank paper stays blank and solid black stays solid. Contrast alone makes no difference in Text, as it bends the tones around the same mid-grey that Text cuts at.
- **Use Comparison Picture** shows a gradient and a ball and block in the chosen style, labelled with the style, brightness and contrast. Print it once per style to compare them on paper.
- Shows the connection and job status, a preview that matches the print exactly, and a darkness setting from 1 (pale grey) to 100 (solid black). Darkness is how hot the print head runs, so it shows on paper, not in the preview.
- Prints to MXW01s, and experimentally to PD01s. The model comes from the name the printer gives itself; others are shown as unsupported.
- Saves several printers, with names. **Printers** finds those nearby (closest first), and Identify prints a strip with a printer's name. Printing goes only to the active printer, which the app and share sheet share; the sheet lets you switch. With none saved, the first printer found is saved. Printer identifiers differ between devices, so each device keeps its own list.
- Lets go of the printer after 10 seconds idle, or as soon as the app goes to the background, so another device can use it.
- If the printer is off or busy with another device, asks you to switch it on and keeps trying for about 45 seconds. Printing starts by itself once it's found, and you can cancel. If it can't be reached, offers Try Again.
- Reports out of paper, overheating, low battery, Bluetooth off, and dropped connections in plain words.

## Project layout

```
PocketPrinter.xcodeproj      The app (iPhone), its share extension, and UI tests
PocketPrinter/               SwiftUI app (the screen and the app lifecycle)
ShareExtension/              The share sheet entry point
ShareExtension-Info.plist    When the share sheet offers Pocket Printer (exactly one image or PDF)
PocketPrinterUITests/        Shares a photo from Photos in the simulator and checks the print sheet
Packages/MXW01Kit/
  Sources/MXW01Kit/          Protocol, image packing, print job and connection logic
                             No CoreBluetooth here, so it is fully testable on a Mac
  Sources/MXW01Bluetooth/    The CoreBluetooth adapter, a thin layer over MXW01Kit
  Sources/PocketPrinterUI/   SwiftUI pieces shared by the app and the share sheet
  Tests/MXW01KitTests/       Tests, including a fake printer that stands in for Bluetooth
PocketPrinter/Assets.xcassets  The app icon (iPhone, and a three-layer version for Vision Pro)
tools/make_icon.py           Draws the icon. Run `python3 tools/make_icon.py` (needs Pillow) after changing it
docs/PD01-protocol.md        How we talk to a PD01, which is not yet confirmed
docs/MXW01-protocol.md       How the printer protocol works, and what's confirmed
BRIEF.md                     The original brief and ways of working
```

The app talks to the printer through the `PrinterTransport` protocol. The app uses `BluetoothPrinterTransport`, and the tests use `FakePrinter`, which replies as the protocol notes describe and records every byte sent.

## Building and running

You need Xcode 26 with the **iOS** platform installed (**Xcode › Settings › Components**).

1. Open `PocketPrinter.xcodeproj`.
2. For both the **PocketPrinter** and **ShareExtension** targets, open **Signing & Capabilities** and choose your **Personal Team**. If Xcode says a bundle ID or the App Group is taken, change `com.yamahito` to something unique everywhere it appears, including the App Group in both `.entitlements` files and `SharedSettings.appGroup`.
3. Choose your iPhone as the run destination, then press **⌘R**.
4. On the device, the first time only: trust the developer certificate in **Settings › General › VPN & Device Management**, and turn on **Developer Mode** if asked.

Apps signed with a free account stop opening after 7 days. Run the app from Xcode again to renew it.

## Tests

The tests run on the Mac and don't need a printer:

```bash
cd Packages/MXW01Kit && swift test
```

You can also run them in Xcode: choose the **MXW01Kit** scheme and press **⌘U**.

The UI test shares a photo from Photos in the iPhone simulator and checks the print sheet appears:

```bash
xcodebuild test -project PocketPrinter.xcodeproj -scheme PocketPrinterUITests -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -parallel-testing-enabled NO
```

Tests are named as Given/When/Then scenarios, so the test list reads as the app's behaviour. Development is test-first: each change starts with a failing test.

## Credits

The MXW01 protocol comes from the reverse-engineering in [dave9123/MXW01-catprinter](https://github.com/dave9123/MXW01-catprinter), a fork of [jeremy46231/MXW01-catprinter](https://github.com/jeremy46231/MXW01-catprinter), based on rbaron's catprinter. The PD01 protocol comes from [yeicor/pd01printer](https://github.com/yeicor/pd01printer), with notes from [velikodniy/meowprint](https://github.com/velikodniy/meowprint). All three are MIT-licensed, and the app shows their notices under **About › Acknowledgements** (`Acknowledgement.all` in MXW01Kit).

## Licence

MIT. See [LICENSE](LICENSE). The printer protocols come from the MIT-licensed projects listed under Credits.
