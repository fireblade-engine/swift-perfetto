import Foundation
import Perfetto
import Testing

/// The query program and the viewer read what the library of the same release writes.
extension PerfettoTests {
    private static let isOnGitHub = ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true"

    @Test(.enabled(if: Tools.areExpected, "no archives in dist/"))
    func queryProgramReadsTheRecording() async throws {
        try await withTools { tools, folder in
            let recording = folder.appending(path: "recording.pftrace")
            try sample().write(to: recording)
            let names = try tools.query("select name from slice", of: recording)
            #expect(names.contains("Inner"))
            #expect(names.contains("Copy"))
        }
    }

    @Test(.enabled(if: Tools.areExpected, "no archives in dist/"))
    func pageAllowsNothingFromOutside() async throws {
        try await withTools { tools, folder in
            let page = folder.appending(path: "recording.html")
            try tools.writePage(showing: sample(), to: page)
            let html = String(decoding: try Data(contentsOf: page), as: UTF8.self)
            let start = try #require(html.range(of: "Content-Security-Policy\" content=\""))
            let policy = html[start.upperBound...].prefix { $0 != "\"" }
            // The hash of the start script changes with it.
            let rules = policy.replacing(/'sha256-[A-Za-z0-9+\/=]+'/, with: "HASH").split(separator: "; ").map(String.init)
            #expect(rules == [
                "default-src 'none'", "script-src HASH 'wasm-unsafe-eval' blob:", "worker-src blob:", "style-src 'unsafe-inline' blob:", "font-src data:",
                "img-src data: blob:", "connect-src data: blob:", "form-action 'none'", "base-uri 'none'",
            ])
        }
    }

    /// SwiftPM downloads every binary target of the package, so the tools must not be one.
    @Test(.enabled(if: Tools.areExpected, "no archives in dist/"))
    func packageDoesNotDownloadTheTools() throws {
        let deadline = deadline(for: #function)
        defer { deadline.cancel() }
        let folder = FileManager.default.temporaryDirectory.appending(path: "swift-perfetto-\(UUID().uuidString)")
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").standardizedFileURL
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) }
        }
        let manifest = try run(.named("swift"), ["package", "dump-package", "--package-path", root.path, "--scratch-path", folder.path], in: root)
        #expect(manifest.contains("CPerfetto_"))
        #expect(!manifest.contains("trace_processor_shell"))
    }

    @Test(.enabled(if: Tools.areExpected && isOnGitHub, "needs the archives in dist/ and the browsers of GitHub's runners"), arguments: Browser.allCases)
    func viewerShowsTheLanesAndReachesNobody(in browser: Browser) async throws {
        try await withTools { tools, folder in
            let page = folder.appending(path: "recording.html")
            try tools.writePage(showing: sample(), to: page)
            // The name of a lane is text in the page; bars are only painted.
            let visit = try await browser.visit(page, waitingFor: "Device")
            #expect(visit.text.contains("Device"))
            #expect(visit.stopped == "connect-src")
        }
    }

    /// Runs a test of the tools, and ends the whole run with its name if it hangs.
    private func withTools(_ test: String = #function, _ body: (Tools, URL) async throws -> Void) async throws {
        let deadline = deadline(for: test)
        defer { deadline.cancel() }
        let folder = FileManager.default.temporaryDirectory.appending(path: "swift-perfetto-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) }
        }
        try await body(Tools(into: folder), folder)
    }

    /// Ends the whole run with the test's name, unless cancelled within 5 minutes.
    private func deadline(for test: String) -> DispatchWorkItem {
        // A time limit on the test only cancels its task, which doesn't end a blocking call.
        let deadline = DispatchWorkItem {
            FileHandle.standardError.write(Data("error: \(test) hangs: not done after 5 minutes\n".utf8))
            exit(1)
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(300), execute: deadline)
        return deadline
    }

    private func sample() throws -> Data {
        let recording = try #require(cperfetto_start(1024, 1000))
        defer { cperfetto_stop(recording) }
        record("Outer") { record("Inner") {} }
        let now = cperfetto_now()
        cperfetto_slice("Device", 0, "Copy", now, now + 1000)
        cperfetto_flush_thread("Mark")
        return try #require(read(recording))
    }
}
