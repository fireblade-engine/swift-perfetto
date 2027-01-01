// swift-tools-version: 6.2
import PackageDescription

// BEGIN BINARIES (written by the shared-actions manifest writer; empty on main, filled at release tags)
let binaries: [Target] = []
// END BINARIES

// BEGIN PLATFORMS (written by the shared-actions manifest writer from its platforms.json; empty on main)
let platforms: [SupportedPlatform] = []
// END PLATFORMS

// Perfetto is C++ behind its C interface, and uses sockets.
let systemLibraries: [LinkerSetting] = [
    .linkedLibrary("c++", .when(platforms: [.macOS, .iOS, .tvOS, .visionOS])),
    .linkedLibrary("stdc++", .when(platforms: [.linux])),
    .linkedLibrary("ws2_32", .when(platforms: [.windows]))
]

let package = Package(
    name: "swift-perfetto",
    platforms: platforms.isEmpty ? nil : platforms, // SwiftPM rejects an empty list
    products: [.library(name: "Perfetto", targets: ["Perfetto"])],
    targets: binaries + [
        .target(
            name: "Perfetto",
            dependencies: binaries.map { .target(name: $0.name) },
            linkerSettings: systemLibraries
        ),
        .testTarget(name: "PerfettoTests", dependencies: ["Perfetto"], linkerSettings: systemLibraries)
    ]
)
