import Foundation

/// The unpacked archive with Perfetto's query program and viewer, as `dist/` holds it after a build.
struct Tools {
    private let bundle: URL

    /// Nil where no such archive lies, as in a checkout of a release.
    static let archive: URL? = {
        let dist = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../dist").standardizedFileURL
        #if os(macOS)
        let file = dist.appending(path: "trace_processor_shell_Apple.artifactbundle.zip")
        #elseif os(Windows)
        let file = dist.appending(path: "trace_processor_shell_Windows.artifactbundle.zip")
        #else
        let file = dist.appending(path: "trace_processor_shell_Linux.artifactbundle.zip")
        #endif
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }()

    init(unpacking archive: URL, into folder: URL) throws {
        try run("cmake", ["-E", "tar", "xf", archive.path], in: folder)
        bundle = folder.appending(path: "trace_processor_shell.artifactbundle")
    }

    /// The result of a query as text with a line per row.
    func query(_ sql: String, of recording: URL) throws -> String {
        #if os(macOS)
        let program = bundle.appending(path: "bin/arm64-apple-macosx/trace_processor_shell")
        #elseif os(Windows)
        let program = bundle.appending(path: "bin/x86_64-unknown-windows-msvc/trace_processor_shell.exe")
        #else
        let program = bundle.appending(path: "bin/x86_64-unknown-linux-gnu/trace_processor_shell")
        #endif
        return try run(program.path, ["query", "--no-agent", recording.path, sql], in: bundle)
    }

    /// A page that shows the recording.
    func writePage(showing recording: Data, to page: URL) throws {
        var html = try Data(contentsOf: bundle.appending(path: "runtime/trace_viewer.html"))
        html.append(Data(#"<script type="application/octet-stream" id="recording">"#.utf8))
        html.append(recording.base64EncodedData())
        html.append(Data("</script>".utf8))
        try html.write(to: page)
    }
}

/// What a program printed. Programs without a folder are looked up in the `PATH`.
@discardableResult
private func run(_ program: String, _ arguments: [String], in folder: URL) throws -> String {
    let process = Process()
    #if os(Windows)
    process.executableURL = URL(filePath: program.contains("/") ? program : "C:/Windows/System32/cmd.exe")
    process.arguments = program.contains("/") ? arguments : ["/c", program] + arguments
    #else
    process.executableURL = URL(filePath: program.contains("/") ? program : "/usr/bin/env")
    process.arguments = program.contains("/") ? arguments : [program] + arguments
    #endif
    process.currentDirectoryURL = folder
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    let text = try output.fileHandleForReading.readToEnd() ?? Data()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw ToolFailure(program: program, status: process.terminationStatus)
    }
    return String(decoding: text, as: UTF8.self)
}

struct ToolFailure: Error {
    let program: String
    let status: Int32
}
