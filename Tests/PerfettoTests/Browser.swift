import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A browser that a test drives through the driver program of its makers (W3C WebDriver).
///
/// GitHub's runners have the browsers and their drivers.
enum Browser: String, CaseIterable {
    case chrome, edge, firefox
    #if os(macOS)
    case safari
    #endif

    private func driver() throws -> Driver {
        switch self {
        case .chrome: try Driver(folderVariable: "CHROMEWEBDRIVER", name: "chromedriver", port: 9600)
        case .edge: try Driver(folderVariable: "EDGEWEBDRIVER", name: "msedgedriver", port: 9601)
        case .firefox: try Driver(folderVariable: "GECKOWEBDRIVER", name: "geckodriver", port: 9602)
        #if os(macOS)
        case .safari: try Driver(program: URL(filePath: "/usr/bin/safaridriver"), port: 9603)
        #endif
        }
    }

    private var capabilities: Capabilities {
        switch self {
        case .chrome: Capabilities(browserName: "chrome", chrome: Arguments(args: ["--headless=new"]))
        // Ubuntu doesn't let Edge build its sandbox. The test only opens a page it wrote itself.
        // A slowly starting Edge sometimes never reports the end of its own first page, and its driver would wait for that before it
        // opens ours. So it doesn't wait for pages; the test waits for the text itself.
        case .edge: Capabilities(browserName: "MicrosoftEdge", pageLoadStrategy: "none", edge: Arguments(args: ["--headless=new", "--no-sandbox"]))
        case .firefox: Capabilities(browserName: "firefox", firefox: Arguments(args: ["-headless"]))
        #if os(macOS)
        case .safari: Capabilities(browserName: "safari")
        #endif
        }
    }

    /// Opens the page, waits until it shows the text or a minute has passed, and returns what it shows and what its policy stops then.
    func visit(_ page: URL, waitingFor expected: String) async throws -> Visit {
        let driver = try driver()
        let process = Process()
        process.executableURL = driver.program
        process.arguments = ["--port=\(driver.port)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let running = try Running(process)
        defer { running.stop() }

        let sessions = driver.address.appending(path: "session")
        let session = try await sessions.appending(path: start(at: sessions))
        var address = page
        #if os(macOS)
        // Safari's driver may not open files, so Safari gets the page from a server on this computer.
        let port = 9604
        let server = self == .safari ? try await Self.serve(page.deletingLastPathComponent(), port: port) : nil
        defer { server?.stop() }
        if self == .safari, let served = URL(string: "http://127.0.0.1:\(port)/\(page.lastPathComponent)") { address = served }
        #endif
        try await send(Address(url: address), to: session.appending(path: "url"))
        var text = ""
        for _ in 0..<60 where !text.contains(expected) {
            try await Task.sleep(for: .seconds(1))
            text = try await evaluate("return document.body?.innerText ?? ''", in: session)
        }
        // The address belongs to nobody, so an answer can't be the reason that nothing is stopped.
        let stopped = try await evaluate("""
        return new Promise((resolve) => {
          addEventListener('securitypolicyviolation', (event) => resolve(event.effectiveDirective), {once: true});
          fetch('https://outside.invalid/').catch(() => setTimeout(() => resolve('nothing'), 5000));
        })
        """, in: session)
        var end = URLRequest(url: session)
        end.httpMethod = "DELETE"
        try await send(end)
        return Visit(text: text, stopped: stopped)
    }

    /// The identifier of a new session. The driver needs a moment until it listens.
    private func start(at sessions: URL) async throws -> String {
        let body = NewSession(capabilities: NewSession.Wanted(alwaysMatch: capabilities))
        for _ in 0..<20 {
            do {
                return try await JSONDecoder().decode(Answer<Session>.self, from: send(body, to: sessions)).value.sessionId
            } catch let error as URLError where error.code != .timedOut {
                try await Task.sleep(for: .milliseconds(500))
            }
        }
        throw Error(reason: "the driver of \(self) doesn't listen")
    }

    private func evaluate(_ script: String, in session: URL) async throws -> String {
        try await JSONDecoder().decode(Answer<String>.self, from: send(Script(script: script), to: session.appending(path: "execute/sync"))).value
    }

    @discardableResult
    private func send(_ body: some Encodable, to url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await send(request)
    }

    @discardableResult
    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw Error(reason: "\(self): \(String(decoding: data, as: UTF8.self))")
        }
        return data
    }

    #if os(macOS)
    /// Serves the folder on this computer until the process is stopped, and returns once it answers.
    private static func serve(_ folder: URL, port: Int) async throws -> Running {
        let server = Process()
        server.executableURL = URL(filePath: "/usr/bin/env")
        server.arguments = ["python3", "-m", "http.server", "\(port)", "--bind", "127.0.0.1", "--directory", folder.path]
        server.standardOutput = FileHandle.nullDevice
        server.standardError = FileHandle.nullDevice
        let running = try Running(server)
        guard let root = URL(string: "http://127.0.0.1:\(port)/") else { throw Error(reason: "no address for the port \(port)") }
        // It needs some seconds until it listens.
        for _ in 0..<60 {
            do {
                _ = try await URLSession.shared.data(from: root)
                return running
            } catch let error as URLError where error.code != .timedOut {
                try await Task.sleep(for: .milliseconds(500))
            }
        }
        running.stop()
        throw Error(reason: "the server for \(folder.path) doesn't listen")
    }
    #endif
}

extension Browser {
    /// What a page showed, and which rule of its policy stopped a request to another address ("nothing" if none did).
    struct Visit {
        let text: String
        let stopped: String
    }

    struct Error: Swift.Error {
        let reason: String
    }

    private struct Driver {
        let program: URL
        let port: Int
        let address: URL

        init(program: URL, port: Int) throws {
            guard let address = URL(string: "http://127.0.0.1:\(port)") else { throw Error(reason: "no address for the port \(port)") }
            self.program = program
            self.port = port
            self.address = address
        }

        /// A driver in the folder that a variable of the environment names.
        init(folderVariable: String, name: String, port: Int) throws {
            // On Windows the runners write the names in another case, which makes no difference to Windows.
            guard let folder = ProcessInfo.processInfo.environment.first(where: { $0.key.uppercased() == folderVariable })?.value else {
                throw Error(reason: "\(folderVariable) is not set")
            }
            #if os(Windows)
            let file = "\(name).exe"
            #else
            let file = name
            #endif
            try self.init(program: URL(filePath: folder).appending(path: file), port: port)
        }
    }
}

// What is sent to a driver and comes back, as the WebDriver standard and the makers of the browsers name it.
extension Browser {
    private struct NewSession: Encodable {
        let capabilities: Wanted

        struct Wanted: Encodable {
            let alwaysMatch: Capabilities
        }
    }

    private struct Capabilities: Encodable {
        let browserName: String
        var pageLoadStrategy: String?
        var chrome: Arguments?
        var edge: Arguments?
        var firefox: Arguments?

        enum CodingKeys: String, CodingKey {
            case browserName
            case pageLoadStrategy
            case chrome = "goog:chromeOptions"
            case edge = "ms:edgeOptions"
            case firefox = "moz:firefoxOptions"
        }
    }

    private struct Arguments: Encodable {
        let args: [String]
    }

    private struct Address: Encodable {
        let url: URL
    }

    private struct Script: Encodable {
        let script: String
        let args: [String] = []
    }

    private struct Answer<Value: Decodable>: Decodable {
        let value: Value
    }

    private struct Session: Decodable {
        let sessionId: String
    }
}
