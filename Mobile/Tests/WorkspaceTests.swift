import XCTest
import ReachKit
@testable import Studi0Gen

final class WorkspaceTests: XCTestCase {
    func testRetryIntentSurvivesPersistenceWithSameIDAndReference() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = WorkspaceFiles(root: root)
        let request = ReachGenerationRequest(modelID: "flux2-klein", prompt: "A literal prompt with $() and newlines\nretained", referenceID: UUID())
        let record = MobileJob(request: request, status: ReachRemoteJob(id: request.id, state: "Pending", detail: "Unconfirmed"), createdAt: Date(), confirmed: false)
        try files.save([record], name: "jobs.json", hostID: "host-a")
        let recovered = try XCTUnwrap(files.load([MobileJob].self, name: "jobs.json", hostID: "host-a")?.first)
        XCTAssertEqual(recovered.id, request.id)
        XCTAssertEqual(recovered.request.referenceID, request.referenceID)
        XCTAssertEqual(recovered.request.prompt, request.prompt)
        XCTAssertFalse(recovered.confirmed)
        XCTAssertNil(files.load([MobileJob].self, name: "jobs.json", hostID: "host-b"))
    }
    func testOutputsAreScopedToHostAndOnlyKnownMediaExtensions() {
        let files = WorkspaceFiles(root: URL(fileURLWithPath: "/test"))
        let request = ReachGenerationRequest(modelID: "flux2-klein", prompt: "test")
        var record = MobileJob(request: request, status: ReachRemoteJob(id: request.id, state: "Completed", detail: "", hasResult: true, resultExtension: "png"), createdAt: Date(), confirmed: true)
        XCTAssertNotEqual(files.output(hostID: "host-a", job: record), files.output(hostID: "host-b", job: record))
        record.status.resultExtension = "../../secret"
        XCTAssertNil(files.output(hostID: "host-a", job: record))
    }
    func testEmptySeedCreatesExplicitRandomSeedAndRejectsOverflow() throws {
        var draft = validDraft()
        XCTAssertNotNil(try draft.request(referenceID: nil).seed)
        draft.seed = "4294967295"; XCTAssertEqual(try draft.request(referenceID: nil).seed, UInt32.max)
        draft.seed = "4294967296"; XCTAssertThrowsError(try draft.request(referenceID: nil))
        draft.seed = "-1"; XCTAssertThrowsError(try draft.request(referenceID: nil))
    }
    func testCanvasAndGuidanceRejectInvalidInput() {
        var draft = validDraft(); draft.width = 513
        XCTAssertThrowsError(try draft.request(referenceID: nil))
        draft.width = 512; draft.guidance = .nan
        XCTAssertThrowsError(try draft.request(referenceID: nil))
        draft.guidance = 1; draft.height = 0
        XCTAssertThrowsError(try draft.request(referenceID: nil))
    }
    func testFamilySpecificTemporalCounts() throws {
        var draft = validDraft(); draft.kind = "video"; draft.modelID = "ltx23-distilled-i8"; draft.frames = 49
        XCTAssertEqual(try draft.request(referenceID: nil).frames, 49)
        draft.frames = 50; XCTAssertThrowsError(try draft.request(referenceID: nil))
        draft.modelID = "wan22-ti2v"; draft.frames = 45
        XCTAssertEqual(try draft.request(referenceID: nil).frames, 45)
        draft.frames = 46; XCTAssertThrowsError(try draft.request(referenceID: nil))
        draft.modelID = "h3"; draft.frames = 56
        XCTAssertEqual(try draft.request(referenceID: nil).frames, 56)
        draft.frames = 49; XCTAssertThrowsError(try draft.request(referenceID: nil))
    }
    func testImageRequestsOmitTemporalFramesAndPreserveReference() throws {
        let reference = UUID()
        let request = try validDraft().request(referenceID: reference)
        XCTAssertNil(request.frames); XCTAssertEqual(request.referenceID, reference)
    }
    func testRemovalDeletesOnlySelectedHostsCopies() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = WorkspaceFiles(root: root)
        let request = ReachGenerationRequest(modelID: "sdxl", prompt: "test")
        let record = MobileJob(request: request, status: ReachRemoteJob(id: request.id, state: "Completed", detail: "", hasResult: true, resultExtension: "png"), createdAt: Date(), confirmed: true)
        let first = try XCTUnwrap(files.output(hostID: "first", job: record))
        let other = try XCTUnwrap(files.output(hostID: "other", job: record))
        try files.write(Data([1]), to: first)
        try files.write(Data([2]), to: other)
        try files.write(Data([3]), to: files.reference(hostID: "first", id: record.id))
        try files.save([record.id], name: "removed-jobs.json", hostID: "first")
        try files.removeCopies(hostID: "first", job: record)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.reference(hostID: "first", id: record.id).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
        XCTAssertEqual(files.load([UUID].self, name: "removed-jobs.json", hostID: "first"), [record.id])
        XCTAssertNil(files.load([UUID].self, name: "removed-jobs.json", hostID: "other"))
        try files.removeCopies(hostID: "first", job: record)
    }
    #if targetEnvironment(simulator)
    @MainActor func testExistingReachPairingConnectsWithoutAnotherCode() async throws {
        try XCTSkipUnless(try ReachPhonePairing.savedMacs().isEmpty, "Requires an isolated simulator without saved Reach pairing.")
        let prefs = UserDefaults.standard
        let keys = ["lastWorkspaceHost", "lastWorkspaceName", "workspaceManualDisconnect", "mobileDraft"]
        let previous = keys.map { ($0, prefs.object(forKey: $0)) }
        keys.forEach { prefs.removeObject(forKey: $0) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let namespace = "design.timothynice.stud0gen.test.\(UUID())"
        let host = ReachPeer(role: .host, name: namespace, storageNamespace: namespace + ".mac")
        let reach = ReachPeer(role: .client, name: "Reach test phone", storageNamespace: namespace + ".phone")
        let studio = WorkspaceStore(root: root)
        defer {
            studio.background(); studio.peer.stopBrowsing()
            reach.disconnect(); host.stopHosting()
            try? reach.publishPhonePairing([])
            try? reach.forgetTrustedDevices(); try? host.forgetTrustedDevices()
            try? FileManager.default.removeItem(at: root)
            previous.forEach { prefs.set($0.1, forKey: $0.0) }
        }

        host.startHosting()
        try await waitForPairing("fixture host starts") { host.listeningPort != nil }
        reach.connect(host: "127.0.0.1", port: try XCTUnwrap(host.listeningPort))
        try await waitForPairing("initial Reach pairing prompts both devices") { host.requiresApproval && reach.requiresApproval }
        XCTAssertEqual(host.pairingCode, reach.pairingCode)
        host.approvePairing(); reach.approvePairing()
        try await waitForPairing("Reach establishes desktop trust") { host.connected && reach.connected }
        let phoneIdentity = try XCTUnwrap(host.remoteIdentity)
        let mac = SavedMac(identity: try XCTUnwrap(reach.remoteIdentity), name: "Paired Mac")
        try reach.publishPhonePairing([mac])
        reach.disconnect()
        try await waitForPairing("Reach frees the host connection") { !host.hasActiveTransport }

        studio.activate()
        XCTAssertEqual(studio.savedMacs.map(\.id), [mac.id])
        XCTAssertTrue(studio.peer.reuseReachPhonePairing)
        try await waitForPairing("Stud0Gen reconnects to the saved Mac") { studio.connected }
        XCTAssertEqual(host.remoteIdentity, phoneIdentity)
        XCTAssertTrue(host.reusedDesktopPairing)
        XCTAssertTrue(host.remoteServiceOnly)
        XCTAssertFalse(host.supportsDesktopControl)
        XCTAssertFalse(studio.peer.requiresApproval)

        studio.disconnect()
        studio.activate()
        XCTAssertFalse(studio.peer.hasActiveTransport, "An explicit disconnect must suppress auto reconnect.")
        try reach.publishPhonePairing([])
        studio.activate()
        XCTAssertTrue(studio.savedMacs.isEmpty, "An unpaired Mac must disappear on return to the app.")
    }

    @MainActor private func waitForPairing(_ detail: String, until condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(15)
        while !condition(), Date() < deadline { try await Task.sleep(for: .milliseconds(100)) }
        if !condition() { throw NSError(domain: "Shared pairing integration", code: 1, userInfo: [NSLocalizedDescriptionKey: detail]) }
    }
    #endif
    private func validDraft() -> GenerationDraft {
        var draft = GenerationDraft(); draft.modelID = "flux2-klein"; draft.prompt = "A glass sculpture"; draft.width = 512; draft.height = 512
        return draft
    }
}
