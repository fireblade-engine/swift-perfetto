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
        try run(.named("cmake"), ["-E", "tar", "xf", archive.path], in: folder)
        bundle = folder.appending(path: "trace_processor_shell.artifactbundle")
    }

    /// The result of a query as text with a line per row, between the lines the program logs.
    func query(_ sql: String, of recording: URL) throws -> String {
        #if os(macOS)
        let program = bundle.appending(path: "bin/arm64-apple-macosx/trace_processor_shell")
        #elseif os(Windows)
        let program = bundle.appending(path: "bin/x86_64-unknown-windows-msvc/trace_processor_shell.exe")
        #else
        let program = bundle.appending(path: "bin/x86_64-unknown-linux-gnu/trace_processor_shell")
        #endif
        return try run(.file(program), ["query", "--no-agent", recording.path, sql], in: bundle)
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

/// A program to run: a file, or a name that is looked up in the `PATH`.
enum Program {
    case file(URL)
    case named(String)
}

/// What a program printed.
@discardableResult
func run(_ program: Program, _ arguments: [String], in folder: URL) throws -> String {
    let process = Process()
    switch program {
    case .file(let file):
        process.executableURL = file
        process.arguments = arguments
    case .named(let name):
        #if os(Windows)
        process.executableURL = URL(filePath: "C:/Windows/System32/cmd.exe")
        process.arguments = ["/c", name] + arguments
        #else
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = [name] + arguments
        #endif
    }
    process.currentDirectoryURL = folder
    let output = Pipe()
    process.standardOutput = output
    // The errors go the same way: a program that hangs must not hold the test run's own, or the run outlasts its deadline. What it
    // printed is only seen if it ends.
    process.standardError = output
    let running = try Running(process)
    let text = try output.fileHandleForReading.readToEnd() ?? Data()
    running.waitForEnd()
    guard process.terminationStatus == 0 else {
        throw Tools.Error(program: program, status: process.terminationStatus, output: String(decoding: text, as: UTF8.self))
    }
    return String(decoding: text, as: UTF8.self)
}

extension Tools {
    /// A program that failed.
    struct Error: Swift.Error {
        let program: Program
        let status: Int32
        let output: String
    }
}

/// A program that was started, and how to wait for its end.
///
/// `waitUntilExit()` isn't used: called from async code it sometimes never returns, because nobody hands it the program's end.
struct Running {
    private let process: Process
    private let ended = DispatchSemaphore(value: 0)

    init(_ process: Process) throws {
        self.process = process
        process.terminationHandler = { [ended] _ in ended.signal() }
        try process.run()
    }

    /// Blocks until the program has ended. Foundation signals that on a queue of its own.
    func waitForEnd() {
        ended.wait()
    }

    /// Ends the program and waits until it is gone.
    func stop() {
        #if os(Windows)
        process.terminate()
        #else
        // On Linux the drivers outlive the signal that `terminate()` sends.
        kill(process.processIdentifier, SIGKILL)
        #endif
        waitForEnd()
    }
}

/// Ends the whole run with the test's name, unless cancelled in time. A time limit on the test only cancels its task, which doesn't
/// end a blocking call.
func deadline(for test: String, after time: DispatchTimeInterval) -> DispatchWorkItem {
    let deadline = DispatchWorkItem {
        FileHandle.standardError.write(Data("error: \(test) hangs: not done in time\n".utf8))
        exit(1)
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + time, execute: deadline)
    return deadline
}
