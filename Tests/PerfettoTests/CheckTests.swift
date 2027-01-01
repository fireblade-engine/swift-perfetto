import Foundation
import Testing

/// The checks that keep a bad build from being released, tried with what they have to stop.
extension PerfettoTests {
    #if os(Windows)
    private static let isOnWindows = true
    #else
    private static let isOnWindows = false
    #endif

    @Test(.disabled(if: isOnWindows, "`bash` is another program there; the script is the same on every system"), arguments: LicenseCase.allCases)
    func licenseCheckStopsAndSaysWhy(_ example: LicenseCase) throws {
        let deadline = deadline(for: #function, after: .seconds(300))
        defer { deadline.cancel() }
        let folder = FileManager.default.temporaryDirectory.appending(path: "swift-perfetto-\(UUID().uuidString)")
        let viewer = folder.appending(path: "viewer/v1")
        let programs = folder.appending(path: "programs")
        try FileManager.default.createDirectory(at: viewer, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: programs, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) }
        }
        try example.write(into: folder)
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Scripts/check-viewer-licenses.sh").standardizedFileURL
        let check = {
            try run(.named("env"), ["PATH=\(programs.path):/usr/bin:/bin", "bash", script.path, "viewer", "licenses.txt", "upstream.json"], in: folder)
        }
        guard let reason = example.reason else {
            _ = try check()
            return
        }
        let failure = #expect(throws: Tools.Error.self) { try check() }
        #expect(failure?.output.contains(reason) == true)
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
    enum LicenseCase: CaseIterable {
        case complete, noMadeParts, noLicenses, noUpstream, noEngine, emptyEngine, unreadableEngine, folderAsEngine, failingSearch
        case noTag, uncheckedRelease, noNames, unlistedPackage, unlistedMadePart

        var reason: String? {
            switch self {
            case .complete, .noMadeParts: nil
            case .noLicenses: "licenses.txt is missing, empty or unreadable"
            case .noUpstream: "upstream.json is missing, empty or unreadable"
            case .noEngine, .emptyEngine, .unreadableEngine, .folderAsEngine: "engine_bundle.js is missing, empty or unreadable"
            case .failingSearch: "grep can't read the files to check"
            case .noTag: "names no tag"
            case .uncheckedRelease: "check the licenses"
            case .noNames: "no longer names its packages"
            case .unlistedPackage, .unlistedMadePart: "has no license of other"
            }
        }

        /// The licenses file, `upstream.json` and the viewer, complete but for what the case is about.
        func write(into folder: URL) throws {
            let engine = "viewer/v1/engine_bundle.js"
            var files = [
                "upstream.json": self == .noTag ? "{}\n" : "{ \"tag\": \"v1.0\" }\n",
                "licenses.txt": "Checked against Perfetto \(self == .uncheckedRelease ? "v0.9" : "v1.0").\n- listed\n",
                "viewer/v1/frontend_bundle.js": self == .noNames ? "x\n" : "node_modules/.pnpm/a@1/node_modules/\(self == .unlistedPackage ? "other" : "listed")/x.js\n",
                engine: "#region \\0\(self == .unlistedMadePart ? "other" : "listed")/x.js\n",
            ]
            switch self {
            case .noMadeParts: files[engine] = "x\n"
            case .emptyEngine: files[engine] = ""
            case .noLicenses: files["licenses.txt"] = nil
            case .noUpstream: files["upstream.json"] = nil
            case .noEngine: files[engine] = nil
            case .folderAsEngine:
                files[engine] = nil
                try FileManager.default.createDirectory(at: folder.appending(path: "\(engine)/x"), withIntermediateDirectories: true)
            default: break
            }
            for (name, text) in files {
                try Data(text.utf8).write(to: folder.appending(path: name))
            }
            if self == .unreadableEngine {
                try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.appending(path: engine).path)
            }
            if self == .failingSearch {
                // A `grep` that finds the tag and then can't read the viewer.
                let search = folder.appending(path: "programs/grep")
                try Data("#!/bin/sh\ncase \"$*\" in *_bundle.js*) exit 2 ;; esac\nexec /usr/bin/grep \"$@\"\n".utf8).write(to: search)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: search.path)
            }
        }
    }
}
