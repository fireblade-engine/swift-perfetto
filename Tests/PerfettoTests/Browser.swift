import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A browser that a test drives without a window, through the driver program of its makers (W3C WebDriver).
///
/// GitHub's runners have the browsers and their drivers, and name the folders of the drivers in the environment.
enum Browser: String, CaseIterable {
    case chrome, edge, firefox

    private var driver: (folder: String, program: String) {
        switch self {
        case .chrome: ("CHROMEWEBDRIVER", "chromedriver")
        case .edge: ("EDGEWEBDRIVER", "msedgedriver")
        case .firefox: ("GECKOWEBDRIVER", "geckodriver")
        }
    }

    private var capabilities: [String: Any] {
        switch self {
        case .chrome: ["browserName": "chrome", "goog:chromeOptions": ["args": ["--headless=new"]]]
        // Ubuntu doesn't let Edge build its sandbox. The test only opens a page it wrote itself.
        case .edge: ["browserName": "MicrosoftEdge", "ms:edgeOptions": ["args": ["--headless=new", "--no-sandbox"]]]
        case .firefox: ["browserName": "firefox", "moz:firefoxOptions": ["args": ["-headless"]]]
        }
    }

    /// Opens the page and returns what it shows once it holds the text, or after a minute.
    func text(of page: URL, waitingFor expected: String) async throws -> String {
        // On Windows the runners write the names in another case, which makes no difference to Windows.
        guard let folder = ProcessInfo.processInfo.environment.first(where: { $0.key.uppercased() == driver.folder })?.value else {
            throw BrowserFailure(reason: "\(driver.folder) is not set")
        }
        #if os(Windows)
        let program = URL(filePath: folder).appending(path: driver.program + ".exe")
        #else
        let program = URL(filePath: folder).appending(path: driver.program)
        #endif
        let port = 9600 + Self.allCases.firstIndex(of: self)!
        let process = Process()
        process.executableURL = program
        process.arguments = ["--port=\(port)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer { process.terminate() }

        let sessions = URL(string: "http://127.0.0.1:\(port)/session")!
        let answer = try await start(at: sessions)
        guard let identifier = (answer as? [String: Any])?["sessionId"] as? String else {
            throw BrowserFailure(reason: "no session: \(answer)")
        }
        let session = sessions.appending(path: identifier)
        _ = try await post(["url": page.absoluteString], to: session.appending(path: "url"))
        var text = ""
        for _ in 0..<60 where !text.contains(expected) {
            try await Task.sleep(for: .seconds(1))
            text = try await post(["script": "return document.body.innerText", "args": [Any]()], to: session.appending(path: "execute/sync")) as? String ?? ""
        }
        var end = URLRequest(url: session)
        end.httpMethod = "DELETE"
        _ = try await URLSession.shared.data(for: end)
        return text
    }

    /// The driver needs a moment until it listens.
    private func start(at sessions: URL) async throws -> Any {
        for _ in 0..<20 {
            do {
                return try await post(["capabilities": ["alwaysMatch": capabilities]], to: sessions)
            } catch is URLError {
                try await Task.sleep(for: .milliseconds(500))
            }
        }
        return try await post(["capabilities": ["alwaysMatch": capabilities]], to: sessions)
    }

    private func post(_ body: [String: Any], to url: URL) async throws -> Any {
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let answer = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard (response as? HTTPURLResponse)?.statusCode == 200, let value = answer?["value"] else {
            throw BrowserFailure(reason: String(decoding: data, as: UTF8.self))
        }
        return value
    }
}

struct BrowserFailure: Error {
    let reason: String
}
