import XCTest
@testable import FlingKit

/// Choosing another TV cancels a connect still in progress. That must tear the
/// old transport down at once, not leave the remote waiting on a TV that has
/// gone silent.
final class AndroidTVCancelTests: XCTestCase {
    private var directory: URL?

    override func tearDownWithError() throws {
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private func store(paired hosts: [String]) throws -> ATVCertificateStore {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fling-atv-cancel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        directory = dir
        try Data().write(to: dir.appendingPathComponent("atv-identity.p12"))
        try Data().write(to: dir.appendingPathComponent("atv-client-cert.der"))
        let store = ATVCertificateStore(directory: dir)
        for host in hosts { store.recordPairedHost(host) }
        return store
    }

    private static func answering() -> FakeTransport {
        let transport = FakeTransport()
        var configure = ProtoWriter()
        configure.message(1) { c in c.varint(1, 0x26F) }
        transport.push(configure.data)
        transport.push(ATVTestHex.data("1200"))         // RemoteSetActive
        transport.push(ATVTestHex.data("c202020801"))   // RemoteStart(on)
        return transport
    }

    private final class Done: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isDone: Bool { lock.lock(); defer { lock.unlock() }; return value }
        func set() { lock.lock(); value = true; lock.unlock() }
    }

    func test_switching_tv_during_a_silent_connect_does_not_hang() async throws {
        let store = try store(paired: ["192.0.2.10", "192.0.2.11"])
        // The first TV accepts TLS and then says nothing.
        let remote = ATVRemoteClient(store: store, transportFactory: { host, _ in
            host == "192.0.2.10" ? FakeTransport() : Self.answering()
        })
        let atv = AndroidTVRemote(store: store, remote: remote, retryWaits: [], refusalMemory: 60)

        let first = Task { try await atv.connect(host: "192.0.2.10") }
        try await Task.sleep(nanoseconds: 100_000_000)   // the first connect is waiting on a read

        let done = Done()
        let second = Task { try await atv.connect(host: "192.0.2.11"); done.set() }
        let started = Date()
        while !done.isDone && Date().timeIntervalSince(started) < 3 {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(done.isDone, "connecting to the second TV waited on the silent first one")
        // Without the fix both tasks stay stuck; don't wait on them then.
        guard done.isDone else { return }
        try await second.value
        _ = try? await first.value
    }
}
