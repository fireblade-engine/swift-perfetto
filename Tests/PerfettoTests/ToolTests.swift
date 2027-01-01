import Foundation
import Perfetto
import Testing

/// The query program and the viewer read what the library of the same release writes.
extension PerfettoTests {
    private static let isOnGitHub = ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true"

    @Test(.enabled(if: Tools.archive != nil, "no archive of the tools in dist/"))
    func queryProgramReadsTheRecording() async throws {
        try await withTools { tools, folder in
            let recording = folder.appending(path: "recording.pftrace")
            try sample().write(to: recording)
            let names = try tools.query("select name from slice", of: recording)
            #expect(names.contains("Inner"))
            #expect(names.contains("Copy"))
        }
    }

    @Test(.enabled(if: Tools.archive != nil && isOnGitHub, "needs the archive in dist/ and the browsers of GitHub's runners"), arguments: Browser.allCases)
    func viewerShowsTheLanes(in browser: Browser) async throws {
        try await withTools { tools, folder in
            let page = folder.appending(path: "recording.html")
            try tools.writePage(showing: sample(), to: page)
            // The name of a lane is text in the page; bars are only painted.
            let text = try await browser.text(of: page, waitingFor: "Device")
            #expect(text.contains("Device"))
        }
    }

    private func withTools(_ body: (Tools, URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "swift-perfetto-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(Tools(unpacking: #require(Tools.archive), into: folder), folder)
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
