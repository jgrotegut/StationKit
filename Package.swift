// swift-tools-version: 6.0
import PackageDescription

// StationKit: what the Research Station apps share.
// - StationKit: the findings file (read and write), the suite's apps and
//   colours as hex, and a ZIP writer. Foundation only, so it tests on Linux.
// - StationUI: SwiftUI pieces every app uses: light/dark colours, the
//   severity palette, Dynamic Type helpers and the primary button.
let package = Package(
    name: "StationKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "StationKit", targets: ["StationKit"]),
        .library(name: "StationUI", targets: ["StationUI"]),
        .library(name: "StationFiles", targets: ["StationFiles"])
    ],
    targets: [
        .target(name: "StationKit"),
        .target(name: "StationUI", dependencies: ["StationKit"]),
        .target(name: "StationFiles"),
        .testTarget(name: "StationKitTests", dependencies: ["StationKit"]),
        .testTarget(name: "StationFilesTests", dependencies: ["StationFiles"])
    ]
)
