// swift-tools-version: 6.2
// The tested core of IOS Scale: everything that makes the app an instrument,
// without any user interface. Targets form a one-way dependency chain that the
// compiler enforces: ScaleInstrument imports Foundation only, so no style or
// UI concern can leak into the measurement itself.

import PackageDescription

let package = Package(
    name: "IOSScaleCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ScaleInstrument", targets: ["ScaleInstrument"]),
        .library(name: "ScaleStore", targets: ["ScaleStore"]),
        .library(name: "ScaleEngine", targets: ["ScaleEngine"]),
        .library(name: "ScaleExport", targets: ["ScaleExport"]),
        .library(name: "ScaleStyle", targets: ["ScaleStyle"]),
    ],
    targets: [
        // Canonical geometry, modality configurations, payloads, context,
        // versions, and the EN/FR modality documentation. Foundation only.
        .target(name: "ScaleInstrument", resources: [.process("Resources")]),
        // SwiftData models, container factory (sync switch), clear-all-data.
        .target(name: "ScaleStore", dependencies: ["ScaleInstrument"]),
        // Measurement session state machine, feedback options, value-free
        // celebration events.
        .target(name: "ScaleEngine", dependencies: ["ScaleInstrument", "ScaleStore"]),
        // CSV/TSV/JSON writers over Sendable snapshots, and the builder that
        // takes those snapshots from the store models.
        .target(name: "ScaleExport", dependencies: ["ScaleInstrument", "ScaleStore"]),
        // Style abstraction and its Classic implementation (SwiftUI).
        .target(name: "ScaleStyle", dependencies: ["ScaleInstrument"]),

        .testTarget(name: "ScaleInstrumentTests", dependencies: ["ScaleInstrument"]),
        .testTarget(name: "ScaleStoreTests", dependencies: ["ScaleStore"]),
        .testTarget(name: "ScaleEngineTests", dependencies: ["ScaleEngine"]),
        .testTarget(name: "ScaleExportTests", dependencies: ["ScaleExport"], resources: [.copy("Golden")]),
        .testTarget(name: "ScaleStyleTests", dependencies: ["ScaleStyle"]),
    ]
)
