# swift-perfetto

[![license](https://img.shields.io/badge/license-MIT-brightgreen.svg)](LICENSE)
[![release](https://img.shields.io/github/v/release/fireblade-engine/swift-perfetto)](https://github.com/fireblade-engine/swift-perfetto/releases/latest)
[![build](https://github.com/fireblade-engine/swift-perfetto/actions/workflows/dependency.yml/badge.svg?branch=main)](https://github.com/fireblade-engine/swift-perfetto/actions/workflows/dependency.yml)

[Perfetto](https://perfetto.dev)'s C library for recording traces, as a Swift package with prebuilt static libraries. A program records what its threads do into memory and saves the last seconds as a file when something interesting happened. Each release also has Perfetto's query program and its viewer for these files. Developed and maintained as part of the [Fireblade Game Engine project](https://github.com/fireblade-engine).

---

## Installation

swift-perfetto requires Swift 6.2 or later and Swift Package Manager (SPM). It supports macOS (arm64), Linux (x86_64), and Windows (x86_64). On Windows, from 60.0.2, the library links with Visual Studio 2022 (Microsoft toolset 14.44) and newer.

Add it to your `Package.swift`:

```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MyApp",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/fireblade-engine/swift-perfetto.git", from: "60.0.2")
    ],
    targets: [
        .executableTarget(
            name: "MyApp",
            dependencies: [.product(name: "Perfetto", package: "swift-perfetto")])
    ]
)
```

> [!IMPORTANT]
> Depend on a release, not on `main`: the prebuilt libraries are attached to releases only.

> [!NOTE]
> The macOS library is arm64 only (Apple silicon Macs); there is no x86_64 slice. With `xcodebuild` or Xcode, build arm64 only: set `ARCHS=arm64` or `EXCLUDED_ARCHS=x86_64`. Otherwise dependency scanning fails with `Unable to resolve module dependency: 'CPerfetto'`. `swift build` on Apple silicon is unaffected.

---

## Quickstart

The `Perfetto` module exposes a small C interface (`cperfetto_*`) over Perfetto's C SDK, whose own header Swift cannot import. It records slices, which are named stretches of time, into a ring buffer:

```swift
import Foundation
import Perfetto

// 4 MB of memory, and every name written again each second.
guard let recording = cperfetto_start(4096, 1000) else { fatalError("Perfetto does not record") }

cperfetto_begin("Load")
cperfetto_begin("Read file")
cperfetto_end()
cperfetto_end()
cperfetto_flush_thread("Saved")

var trace = Data()
let isComplete = withUnsafeMutablePointer(to: &trace) { trace in
    cperfetto_read(recording, { bytes, count, context in
        context!.assumingMemoryBound(to: Data.self).pointee.append(bytes!.assumingMemoryBound(to: UInt8.self), count: count)
    }, trace)
}
if isComplete { try trace.write(to: URL(filePath: "app.pftrace")) }
cperfetto_stop(recording)
```

Every function is documented in `CPerfetto.h`. The library itself is documented on [perfetto.dev](https://perfetto.dev/docs/).

### Reading a recording

Each release has an archive `trace_processor_shell_<Apple|Linux|Windows>.artifactbundle.zip` with what reads the recordings. It is of the same Perfetto release as the library. The Linux program is built from Perfetto's source, so that it also runs on processors without AVX2; the macOS and Windows programs are Google's. SwiftPM doesn't download it; its URL and checksum are in the `Package.swift` of the release.

- `bin/<triple>/trace_processor_shell` answers questions in SQL: `trace_processor_shell query app.pftrace "select name, dur from slice"`.
- `runtime/trace_viewer.html` is Perfetto's viewer as one page. It needs no web server. Its policy stops everything it would load or send by itself; links you click still open. To show a recording, write a copy of the page with this line added at its end, and open the copy in a browser (tested with Chrome, Edge and Firefox on every system, and with Safari on macOS from a local server, because its driver can't open files):

  ```html
  <script type="application/octet-stream" id="recording">BASE64 OF THE RECORDING</script>
  ```

The page is made by `Scripts/viewer-page.py` from Perfetto's own files. The help of its SQL editor (completion and formatting) is left out. Only the style sheet is changed: it has the fonts inside.

---

## Versioning

Versions follow upstream: MAJOR.MINOR is the Perfetto version, and PATCH is the upstream patch × 100 plus the revision of this package. Each release names the exact upstream tag.

---

## Contributing

This project is maintained by [Christian Treffs](https://github.com/ctreffs). Report problems with the library itself [upstream](https://github.com/google/perfetto/issues), and problems with this package [here](https://github.com/fireblade-engine/swift-perfetto/issues).

How to build, test, update, and release it: [dependency repo guide](https://github.com/fireblade-engine/shared-actions/blob/main/docs/dependency-repos.md).

---

## License

The code in this repository is licensed under the MIT License. See [LICENSE](LICENSE) for details.

The packaged library keeps its own license, which your product must also follow: Perfetto, Apache License 2.0, [LICENSES/Perfetto.txt](LICENSES/Perfetto.txt).

The query program and the viewer contain more libraries. Their licenses are in [LICENSES/trace_processor_shell.txt](LICENSES/trace_processor_shell.txt) and [LICENSES/trace_viewer.txt](LICENSES/trace_viewer.txt). They apply only if you pass these two on.
