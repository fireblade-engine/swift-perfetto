// swift-tools-version: 6.2
import PackageDescription

// BEGIN BINARIES (written by the shared-actions manifest writer; empty on main, filled at release tags)
#if os(macOS)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Apple", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.1/CPerfetto_Apple.artifactbundle.zip", checksum: "44db4667cbf816c3fb052c4572915ed01887b09c64eb6c8833c48c5f60ba94ed"),
    .binaryTarget(name: "trace_processor_shell_Apple", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.1/trace_processor_shell_Apple.artifactbundle.zip", checksum: "f41d4595f10ba634e5f940282684ae1e378c0f38c74f446009754a30c0afbf31"),
]
#elseif os(Linux)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Linux", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.1/CPerfetto_Linux.artifactbundle.zip", checksum: "e4b6177ea554baf7f0490935b7b7a8d47bbe442ca844c7644d1e9931da037f02"),
    .binaryTarget(name: "trace_processor_shell_Linux", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.1/trace_processor_shell_Linux.artifactbundle.zip", checksum: "bd753aff15315ff574565d5d01731fdec8b728f42caa6d275e066574ac7e6d64"),
]
#elseif os(Windows)
let binaries: [Target] = [
    .binaryTarget(name: "CPerfetto_Windows", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.1/CPerfetto_Windows.artifactbundle.zip", checksum: "789098c1fdffa78ed4c913d6e38d790a70357b139bcc7ac75855c681c8d3fb3a"),
    .binaryTarget(name: "trace_processor_shell_Windows", url: "https://github.com/fireblade-engine/swift-perfetto/releases/download/60.0.1/trace_processor_shell_Windows.artifactbundle.zip", checksum: "1d2a5b030754d2f411a21eb3d75c27f859b73ec67325dcb913370205bcad8a94"),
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
