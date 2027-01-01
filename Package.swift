// swift-tools-version: 6.2
import PackageDescription

// BEGIN BINARIES (written by the shared-actions manifest writer; empty on main, filled at release tags)
#if os(macOS)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Apple", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.0/CPerfetto_Apple.artifactbundle.zip", checksum: "e43afb644fc836a15ba2e2f72a59de4e51c87060240a839b283ad9f88acefe68"),
]
#elseif os(Linux)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Linux", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.0/CPerfetto_Linux.artifactbundle.zip", checksum: "5ceb10de2f6a84eaccf20a234f42c369c698143c37548d1f6f006f4893263e60"),
]
#elseif os(Windows)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Windows", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.0/CPerfetto_Windows.artifactbundle.zip", checksum: "7dafdbaa618a9b9a99134ad65234e7453e34e17f9cabacf671eade7e7de6819d"),
]
#else
let binaries: [Target] = []
#endif
// END BINARIES

// BEGIN PLATFORMS (written by the shared-actions manifest writer from its platforms.json; empty on main)
let platforms: [SupportedPlatform] = [.macOS("15.0"), .iOS("18.0"), .tvOS("26.0"), .visionOS("26.0")]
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
