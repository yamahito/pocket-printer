# MXW01 Share-to-Print iOS App: Claude Code Brief

## Goal

Build a personal iOS app that prints images to an MXW01 "cat" thermal printer directly from the iOS share menu, without saving anything to the Photos library. I don't want to write code myself; you do the implementation, and I'll build and run it from Xcode on my Mac and report back what happens.

## Scope (version 1)

- A **Share Extension** that accepts images (and ideally PDFs or screenshots) from any app's share sheet.
- The extension hands the image to the main app (via an App Group shared container plus opening the app, or similar), because extensions have tight memory and time limits. The main app does the Bluetooth work.
- A simple main app screen: printer connection status, a preview of the dithered image, a darkness/intensity setting, and a Print button. Remember the last-used printer and reconnect automatically when a print is requested. Release the Bluetooth connection proactively once a job finishes (after a short idle timeout) and when the app goes to the background, so the printer is free for my other device (iPhone or Vision Pro). If the printer is busy with another device, say so clearly and retry rather than failing silently.
- No images are written to the Photos library at any point.

## Printer and protocol

- Target printer: **MXW01** only. Don't attempt to support other cat printer models in v1.
- Use the reverse-engineered protocol documented in the dave9123/MXW01-catprinter project (see its PROTOCOL.md). Port it to Swift using CoreBluetooth. It is Bluetooth LE, so no MFi licensing is needed.
- Image pipeline: scale to the printer's 384-pixel width, convert to greyscale, dither to 1-bit (Floyd–Steinberg as default, with a threshold option), and pack into rows as the protocol expects.
- Handle chunked sending and any flow control or status notifications the protocol defines, and surface errors clearly (printer off, out of paper, disconnected).

## Technical constraints

- Swift and SwiftUI, current Xcode, latest iOS as the deployment target unless there's a good reason otherwise. The app must also run on Apple Vision Pro (visionOS), with the share extension and Bluetooth printing working there too. Prefer a single multiplatform target with shared code; check early that CoreBluetooth and share extensions behave the same on visionOS, flag any gaps, and include visionOS scenarios in the tests (runnable in the visionOS simulator where hardware isn't needed).
- I'm using a **free Apple developer account** for now, so: no capabilities that require a paid account, and keep the setup compatible with personal-team signing. App Groups should work with a free team; if anything doesn't, tell me and suggest a workaround.
- Include the required Bluetooth usage description in Info.plist.
- Keep the project small and readable, with the protocol code separated from the UI so it can be tested on its own.

## How we'll work

- Start by reading the MXW01 protocol notes and summarising the command sequence back to me before writing the app.
- Build in steps: first a bare app that connects and prints a test pattern, then image printing, then the share extension.
- At each step, tell me exactly what to click in Xcode to run it on my iPhone, and what result to look for.
- When something fails, ask me for the Xcode console output rather than guessing.

## Test-driven and behaviour-driven development

- Work test-first throughout. For every change, write a failing test, make it pass with the simplest code, then refactor. Don't write production code without a failing test that needs it.
- Before each step, write the behaviour as Given/When/Then scenarios in plain English and agree them with me. They're the acceptance criteria for that step. For example: *Given the printer is connected, when I share a photo from Safari, then it prints at 384 pixels wide and nothing is added to Photos.*
- Turn each scenario into an automated test (XCTest or Swift Testing; XCUITest for share-sheet and UI flows), and keep them named so they read as the behaviour they check.
- Put CoreBluetooth behind a protocol so a fake printer can stand in for it. Test the command encoding, chunking, flow control and error handling against recorded byte sequences from the MXW01 protocol notes, without needing the real printer.
- Unit-test the image pipeline (scaling, greyscale, dithering, row packing) with small known images and expected bit patterns.
- Keep the whole suite green before moving on to the next step, and tell me which scenarios are passing at each step. Only hardware checks on the real printer should need me.

## Version control

- Before writing any code, run `git init` in the project folder and add a Swift/Xcode `.gitignore` (excluding xcuserdata, DerivedData and build output).
- Commit small and often: at least one commit each time the test suite goes green, with a message that names the behaviour or scenario it delivers.
- Never commit with failing tests on the main branch; use a short-lived branch for anything experimental and rebase onto main to keep history linear.
- When I ask, create a private GitHub repository with the `gh` command-line tool and push to it.

## Out of scope for now

- App Store submission, other printer models, text and label layout tools, and multi-image batches.
