import XCTest
import ReachKit
import CryptoKit
import UIKit
@testable import Studi0Gen

final class WorkspaceTests: XCTestCase {
    func testVideoDraftStoresImageIdentifiersInsteadOfImageBytes() throws {
        var draft = GenerationDraft()
        draft.videoFrames = (0..<10).map { DraftVideoFrame(frameIndex: $0 * 4) }
        draft.endImageID = UUID()
        let data = try JSONEncoder().encode(draft)
        XCTAssertLessThan(data.count, 2000)
        XCTAssertEqual(try JSONDecoder().decode(GenerationDraft.self, from: data), draft)
        XCTAssertEqual(draft.videoImageIDs.count, 11)
    }
    func testVideoInputsSurviveRetryEncoding() throws {
        var request = ReachGenerationRequest(modelID: "ltx25-fast", prompt: "A coastal scene")
        let imageID = UUID()
        request.videoInputs = ReachVideoInputs(keyframes: [ReachVideoFrame(referenceID: imageID, frameIndex: 48, strength: 0.75)], audio: false)
        let restored = try JSONDecoder().decode(ReachGenerationRequest.self, from: JSONEncoder().encode(request))
        XCTAssertEqual(restored.id, request.id)
        XCTAssertEqual(restored.videoInputs, request.videoInputs)
        XCTAssertEqual(restored.videoInputs?.referenceIDs, [imageID])
    }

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
    func testResultExtensionWinsOverLegacyFrameCount() {
        let request = ReachGenerationRequest(modelID: "sdxl", prompt: "Watercolor", frames: 49)
        var record = MobileJob(request: request, status: ReachRemoteJob(id: request.id, state: "Completed", detail: "", hasResult: true, resultExtension: "png"), createdAt: Date(), confirmed: true)
        XCTAssertFalse(record.isVideo)
        XCTAssertFalse(record.active)
        record.status.resultExtension = "mp4"
        XCTAssertTrue(record.isVideo)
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

        let existing = ReachGenerationRequest(modelID: "sdxl", prompt: "Existing Mac result", frames: 1)
        let bytes = Data([5, 8, 13, 21])
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let catalog = Data("""
        [{"id":"sdxl","name":"SDXL","mediaKind":"image","supportsInputImage":true,"defaultWidth":512,"defaultHeight":512,"defaultFrames":1,"defaultSteps":4,"defaultGuidance":7},
         {"id":"h3","name":"H3","mediaKind":"video","supportsInputImage":false,"defaultWidth":512,"defaultHeight":512,"defaultFrames":22,"defaultSteps":4,"defaultGuidance":1}]
        """.utf8)
        var submitted: [ReachGenerationRequest] = []
        var uploaded: [UUID: Data] = [:]
        func completed(_ request: ReachGenerationRequest) -> ReachRemoteJob {
            ReachRemoteJob(id: request.id, state: "Completed", detail: "", hasResult: true,
                resultExtension: request.modelID == "h3" ? "mp4" : "png")
        }
        host.onMessage = { message in
            guard case .serviceRequest(let call) = message else { return }
            do {
                let encoder = JSONEncoder()
                let body: Data
                switch call.operation {
                case "access": body = try encoder.encode(ReachServiceAccess(scopes: ReachServiceScope.allCases, macLibraryAvailable: true))
                case "models": body = catalog
                case "jobs": body = try encoder.encode(submitted.map { ReachRemoteJobSummary(request: $0, job: completed($0)) })
                case "macLibrary": body = try encoder.encode(ReachMacLibraryPage(results: [ReachRemoteJobSummary(request: existing, job: completed(existing))], nextOffset: nil))
                case "submit":
                    let request = try JSONDecoder().decode(ReachGenerationRequest.self, from: call.body)
                    submitted.append(request)
                    body = try encoder.encode(ReachRemoteJob(id: request.id, state: "Queued", detail: ""))
                case "upload":
                    let chunk = try JSONDecoder().decode(ReachUploadChunk.self, from: call.body)
                    uploaded[chunk.id, default: Data()].append(chunk.data)
                    let count = uploaded[chunk.id, default: Data()].count
                    body = try encoder.encode(ReachTransferReceipt(offset: count, complete: count == chunk.total))
                case "download":
                    body = try encoder.encode(ReachDownloadChunk(offset: 0, total: bytes.count, data: bytes, sha256: digest))
                default:
                    host.send(.serviceResponse(.init(id: call.id, error: "Unknown fixture request"))); return
                }
                host.send(.serviceResponse(.init(id: call.id, body: body)))
            } catch { host.send(.serviceResponse(.init(id: call.id, error: error.localizedDescription))) }
        }

        studio.activate()
        XCTAssertEqual(studio.savedMacs.map(\.id), [mac.id])
        XCTAssertTrue(studio.peer.reuseReachPhonePairing)
        try await waitForPairing("Stud0Gen reconnects to the saved Mac") { studio.connected }
        XCTAssertEqual(host.remoteIdentity, phoneIdentity)
        XCTAssertTrue(host.reusedDesktopPairing)
        XCTAssertTrue(host.remoteServiceOnly)
        XCTAssertFalse(host.supportsDesktopControl)
        XCTAssertFalse(studio.peer.requiresApproval)

        try await waitForPairing("catalog becomes ready") { studio.canGenerate }
        await studio.browseMacLibrary()
        XCTAssertEqual(studio.completedJobs.first?.id, existing.id)
        let referenceImage = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { context in
            UIColor.systemOrange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        for kind in ["image", "video"] {
            studio.draft.apply(try XCTUnwrap(studio.models.first { $0.mediaKind == kind }))
            studio.draft.prompt = "Started on phone: \(kind)"
            if kind == "image" { try studio.setReference(referenceImage) }
            else { studio.reference = nil }
            await studio.generate()
            XCTAssertEqual(studio.activeJobs.count, 1)
            await studio.refresh()
            XCTAssertTrue(studio.activeJobs.isEmpty)
            let result = try XCTUnwrap(studio.completedJobs.first { $0.request.prompt == "Started on phone: \(kind)" })
            XCTAssertEqual(result.isVideo, kind == "video")
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(studio.localURL(result))), bytes)
        }
        XCTAssertEqual(studio.unreadResultCount, 2, "Only newly finished jobs are counted, not browsed Mac creations.")
        await studio.refresh()
        XCTAssertEqual(studio.unreadResultCount, 2, "Polling the same results must not increase the badge.")
        studio.selectedTab = 2
        XCTAssertEqual(studio.unreadResultCount, 0)
        studio.selectedTab = 0
        await studio.refresh()
        XCTAssertEqual(studio.unreadResultCount, 0, "Read results stay read.")
        let macResult = try XCTUnwrap(studio.completedJobs.first { $0.id == existing.id })
        XCTAssertNil(studio.localURL(macResult))
        let downloaded = await studio.download(macResult)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(downloaded)), bytes)

        let imageResult = try XCTUnwrap(studio.completedJobs.first { $0.request.prompt == "Started on phone: image" })
        let originalID = try XCTUnwrap(imageResult.request.referenceID)
        studio.reuse(imageResult)
        XCTAssertEqual(studio.reference, uploaded[originalID])
        XCTAssertEqual(studio.draft.prompt, imageResult.request.prompt)
        await studio.generate()
        let reusedID = try XCTUnwrap(submitted.last?.referenceID)
        XCTAssertNotEqual(reusedID, originalID)
        XCTAssertEqual(uploaded[reusedID], uploaded[originalID])
        studio.reuse(macResult)
        XCTAssertNil(studio.reference, "A job without a reference must clear the previous draft reference.")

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
