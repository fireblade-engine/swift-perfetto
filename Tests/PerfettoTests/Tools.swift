import Foundation

/// The unpacked archive with Perfetto's query program and viewer, as `dist/` holds it after a build.
struct Tools {
    private let bundle: URL

    /// The folder with the archives of a build. A checkout of a release has none.
    private static let dist = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../dist").standardizedFileURL

    /// Whether there are archives of a build, so that the one with the tools has to be among them.
    static let areExpected = FileManager.default.fileExists(atPath: dist.path)

    /// Unpacks the archive of this system.
    init(into folder: URL) throws {
        #if os(macOS)
        let family = "Apple"
        #elseif os(Windows)
        let family = "Windows"
        #else
        let family = "Linux"
        #endif
        let archive = Self.dist.appending(path: "trace_processor_shell_\(family).artifactbundle.zip")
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
        throw Tools.Error(program: program, status: process.terminationStatus)
    }
    return String(decoding: text, as: UTF8.self)
}

extension Tools {
    /// A program that failed.
    struct Error: Swift.Error {
        let program: String
        let status: Int32
    }
}
