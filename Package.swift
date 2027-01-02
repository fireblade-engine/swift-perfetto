// swift-tools-version: 6.2
import PackageDescription

// BEGIN BINARIES (written by the shared-actions manifest writer; empty on main, filled at release tags)
#if os(macOS)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Apple", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.2/CPerfetto_Apple.artifactbundle.zip", checksum: "b3e79b84eb266e75d3f6bbda8b7c43c93402e100f9527f225d2a35f017d97ae0"),
    .binaryTarget(name: "trace_processor_shell_Apple", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.2/trace_processor_shell_Apple.artifactbundle.zip", checksum: "ce3f64c3560c9e0f7e81a9eaf26382cf41cf34a5bc864f41021729cda782c8b9"),
]
#elseif os(Linux)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Linux", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.2/CPerfetto_Linux.artifactbundle.zip", checksum: "8ec301e7539968be3f1015fe005ba156a60ef7b16afaf666bb81ad355fe5a9eb"),
    .binaryTarget(name: "trace_processor_shell_Linux", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.2/trace_processor_shell_Linux.artifactbundle.zip", checksum: "b74872c0aa421f7155f343b7bc821fa411485f27c1afd842da98a0ed9edfe955"),
]
#elseif os(Windows)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Windows", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.2/CPerfetto_Windows.artifactbundle.zip", checksum: "22f3b54d2b61e9ff32c359080ad224412ccbc3b1a2bdb822fd1e458420a1733a"),
    .binaryTarget(name: "trace_processor_shell_Windows", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.2/trace_processor_shell_Windows.artifactbundle.zip", checksum: "4d48418d22cbe0015ac46e06baaa0fa017c39396dba47e86350dc20abed03b8d"),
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

// The program that reads recordings and the viewer are in archives of their own. They are not declared as targets, so that
// SwiftPM doesn't download them for everyone who records; who needs them takes URL and checksum from the block above.
let library = binaries.filter { $0.name.hasPrefix("CPerfetto_") }

let package = Package(
    name: "swift-perfetto",
    platforms: platforms.isEmpty ? nil : platforms, // SwiftPM rejects an empty list
    products: [.library(name: "Perfetto", targets: ["Perfetto"])],
    targets: library + [
        .target(
            name: "Perfetto",
            dependencies: library.map { .target(name: $0.name) },
            linkerSettings: systemLibraries
        ),
        .testTarget(name: "PerfettoTests", dependencies: ["Perfetto"], linkerSettings: systemLibraries)
    ]
)
