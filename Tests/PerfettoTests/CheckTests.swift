import Foundation
import Testing

/// The checks that keep a bad build from being released, tried with what they have to stop.
extension PerfettoTests {
    @Test(arguments: [LicenseCase.complete, .noEngine, .emptyEngine, .noTag, .uncheckedRelease, .noNames, .unlistedPackage])
    func licenseCheckStopsAndSaysWhy(_ example: LicenseCase) throws {
        #if !os(Windows) // `bash` is another program there; the script is the same on every system.
        let deadline = deadline(for: #function, after: .seconds(300))
        defer { deadline.cancel() }
        let folder = FileManager.default.temporaryDirectory.appending(path: "swift-perfetto-\(UUID().uuidString)")
        let viewer = folder.appending(path: "viewer/v1")
        try FileManager.default.createDirectory(at: viewer, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) }
        }
        let files = [
            "upstream.json": example == .noTag ? "{}\n" : "{ \"tag\": \"v1.0\" }\n",
            "licenses.txt": "Checked against Perfetto \(example == .uncheckedRelease ? "v0.9" : "v1.0").\n- listed\n",
            "viewer/v1/frontend_bundle.js": example == .noNames ? "x\n" : "node_modules/.pnpm/a@1/node_modules/listed/x.js\n",
            "viewer/v1/engine_bundle.js": example == .emptyEngine ? "" : "#region \\0\(example == .unlistedPackage ? "other" : "listed")/x.js\n",
        ]
        for (name, text) in files where !(example == .noEngine && name.hasSuffix("engine_bundle.js")) {
            try Data(text.utf8).write(to: folder.appending(path: name))
        }
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Scripts/check-viewer-licenses.sh").standardizedFileURL
        let check = { try run(.named("bash"), [script.path, "viewer", "licenses.txt", "upstream.json"], in: folder) }
        guard let reason = example.reason else {
            try check()
            return
        }
        let failure = #expect(throws: Tools.Error.self) { try check() }
        #expect(failure?.output.contains(reason) == true)
        #endif
    }

    @Test func deadlineEndsARunThatHangs() async throws {
        let result = try #require(await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            let deadline = deadline(for: "hung", after: .seconds(1))
            defer { deadline.cancel() }
            hang(for: 30)
        })
        #expect(String(decoding: result.standardErrorContent, as: UTF8.self).contains("error: hung hangs"))
    }
}

/// Stands in for a call that doesn't return in time.
private func hang(for seconds: TimeInterval) {
    Thread.sleep(forTimeInterval: seconds)
}

extension PerfettoTests {
    /// What the license check is given, and what it has to say about it.
    enum LicenseCase {
        case complete, noEngine, emptyEngine, noTag, uncheckedRelease, noNames, unlistedPackage

        var reason: String? {
            switch self {
            case .complete: nil
            case .noEngine, .emptyEngine: "engine_bundle.js is missing, empty or unreadable"
            case .noTag: "names no tag"
            case .uncheckedRelease: "check the licenses"
            case .noNames: "no longer names its packages"
            case .unlistedPackage: "has no license of other"
            }
        }
    }
}
