// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MXW01Kit",
    platforms: [.iOS(.v26), .visionOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "MXW01Kit", targets: ["MXW01Kit"]),
        .library(name: "MXW01Bluetooth", targets: ["MXW01Bluetooth"]),
        .library(name: "PocketPrinterUI", targets: ["PocketPrinterUI"]),
    ],
    targets: [
        // Pure protocol, image packing and print logic. No CoreBluetooth, fully unit-testable.
        .target(name: "MXW01Kit"),
        // The real CoreBluetooth transport. Thin adapter, exercised on the real printer.
        .target(name: "MXW01Bluetooth", dependencies: ["MXW01Kit"]),
        // SwiftUI pieces shared by the app and the share extension.
        .target(name: "PocketPrinterUI", dependencies: ["MXW01Kit"]),
        .testTarget(name: "MXW01KitTests", dependencies: ["MXW01Kit"]),
    ]
)
