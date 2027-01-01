import Foundation
import Perfetto
import Testing

/// One recording per process, so the tests run one after another.
@Suite(.serialized) struct PerfettoTests {
    @Test func slicesAndMarkAreInTheTrace() throws {
        let recording = try #require(cperfetto_start(1024, 1000))
        defer { cperfetto_stop(recording) }
        record("Outer") { record("Inner") {} }
        let now = cperfetto_now()
        cperfetto_slice("Device", 0, "Copy", now, now + 1000)
        cperfetto_flush_thread("Mark")

        let trace = try #require(read(recording))
        for name in ["Outer", "Inner", "Device", "Copy", "Mark"] {
            #expect(trace.contains(name), "\(name) is missing")
        }
    }

    @Test func clockAdvances() {
        let first = cperfetto_now()
        #expect(first > 0)
        #expect(cperfetto_now() >= first)
    }

    @Test func wrappedRingBufferKeepsTheNewestSlicesAndRepeatsTheirNames() throws {
        let trace = try overfilledTrace(repeatNamesEvery: 50)
        #expect(trace.contains("Repeated"))
        #expect(!trace.contains("Oldest"))
        #expect(trace.contains("Newest"))
    }

    @Test func wrappedRingBufferLosesNamesThatAreNotRepeated() throws {
        #expect(try !overfilledTrace(repeatNamesEvery: 0).contains("Repeated"))
    }

    @Test func secondReadHoldsOnlyWhatIsNew() throws {
        let recording = try #require(cperfetto_start(1024, 1000))
        defer { cperfetto_stop(recording) }
        record("First") {}
        cperfetto_flush_thread("Mark 1")
        _ = read(recording)
        record("Second") {}
        cperfetto_flush_thread("Mark 2")

        let trace = try #require(read(recording))
        #expect(trace.contains("Second"))
        #expect(!trace.contains("First"))
    }

    @Test func otherThreadReadsWhileThisOneRecords() async throws {
        let recording = try #require(cperfetto_start(1024, 1000))
        defer { cperfetto_stop(recording) }
        nonisolated(unsafe) let handle = recording
        record("Before") {}
        cperfetto_flush_thread("Mark")
        let reading = Task.detached { read(handle) }
        for _ in 0..<1000 { record("Meanwhile") {} }
        #expect(try #require(await reading.value).contains("Before"))
    }

    @Test(arguments: [0, 4 * 1024 * 1024]) func unusableSizeIsReported(kilobytes: UInt32) throws {
        #expect(cperfetto_start(kilobytes, 1000) == nil)
        // A failed start does not stand in the way of the next one.
        let recording = try #require(cperfetto_start(1024, 1000))
        cperfetto_stop(recording)
    }

    @Test func secondRecordingIsRefused() throws {
        let recording = try #require(cperfetto_start(1024, 1000))
        defer { cperfetto_stop(recording) }
        #expect(cperfetto_start(1024, 1000) == nil)
    }

    @Test func slicesWithoutARecordingAreIgnored() {
        record("Nobody listens") {}
        cperfetto_flush_thread("Mark")
    }

    private func overfilledTrace(repeatNamesEvery milliseconds: UInt32) throws -> Data {
        let recording = try #require(cperfetto_start(256, milliseconds))
        defer { cperfetto_stop(recording) }
        record("Oldest") {}
        for _ in 0..<100 {
            for _ in 0..<200 { record("Repeated") {} }
            Thread.sleep(forTimeInterval: 0.002)
        }
        record("Newest") {}
        cperfetto_flush_thread("Mark")
        return try #require(read(recording))
    }
}

private func record(_ name: String, _ body: () -> Void) {
    cperfetto_begin(name)
    body()
    cperfetto_end()
}

/// The next trace, or nil when Perfetto did not hand over everything.
private func read(_ recording: OpaquePointer) -> Data? {
    var trace = Data()
    let isComplete = withUnsafeMutablePointer(to: &trace) { trace in
        cperfetto_read(recording, { bytes, count, context in
            guard let bytes, let context else { return }
            context.assumingMemoryBound(to: Data.self).pointee.append(bytes.assumingMemoryBound(to: UInt8.self), count: count)
        }, trace)
    }
    return isComplete ? trace : nil
}

private extension Data {
    func contains(_ name: String) -> Bool { range(of: Data(name.utf8)) != nil }
}
