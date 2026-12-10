import XCTest
import H3Core
@testable import Stud0GenApp

final class AgentControlTests: XCTestCase {
    @MainActor func testQueuedRequestUsesNativeGenerationPathAndPersistsItsID() async throws {
        let helper = StudioTests()
        let (studio, root) = try helper.fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        let request = ControlRequest(modelID: "h3", prompt: "Controlled generation")
        let store = ControlStore(root: studio.library.root)
        try store.writeRequest(request)
        studio.pollAgentControl()
        try await helper.waitUntil { !studio.busy }
        XCTAssertEqual(studio.items.first?.id, request.id)
        XCTAssertEqual(studio.items.first?.state, "Failed") // fixture runtime exits 7
        XCTAssertEqual(try store.status(id: request.id)?.state, "Failed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.requestURL(id: request.id).path))
    }

    @MainActor func testQueuedCancellationNeverStartsEngine() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        studio.busy = true
        let store = ControlStore(root: studio.library.root)
        let request = ControlRequest(modelID: "h3", prompt: "Cancel queued job")
        try store.writeRequest(request)
        try store.writeRequest(ControlRequest(action: .cancel, targetID: request.id))
        studio.pollAgentControl()
        XCTAssertEqual(try store.status(id: request.id)?.state, "Cancelled")
        XCTAssertTrue(studio.items.isEmpty)
        XCTAssertNil(studio.process)
    }

    @MainActor func testReplayedRequestDoesNotGenerateTwice() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        let request = ControlRequest(modelID: "h3", prompt: "Previously completed")
        var previous = try request.generation(); previous.state = "Completed"
        studio.items = [previous]
        let store = ControlStore(root: studio.library.root)
        try store.writeRequest(request)
        studio.pollAgentControl()
        XCTAssertEqual(studio.items.count, 1)
        XCTAssertEqual(try store.status(id: request.id)?.state, "Completed")
        XCTAssertNil(studio.process)
    }

    @MainActor func testReplayedTerminalReceiptWithoutHistoryDoesNotStartEngine() throws {
        for state in ["Cancelled", "Rejected"] {
            let (studio, root) = try StudioTests().fixture()
            defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
            let request = ControlRequest(modelID: "h3", prompt: "Previously handled before starting")
            let store = ControlStore(root: studio.library.root)
            try store.writeStatus(ControlStatus(id: request.id, state: state, detail: "Original terminal receipt"))
            try store.writeRequest(request)
            studio.pollAgentControl()
            XCTAssertTrue(studio.items.isEmpty)
            XCTAssertNil(studio.process)
            XCTAssertEqual(try store.status(id: request.id)?.state, state)
            XCTAssertEqual(try store.status(id: request.id)?.detail, "Original terminal receipt")
            XCTAssertFalse(FileManager.default.fileExists(atPath: store.requestURL(id: request.id).path))
        }
    }

    @MainActor func testCancellationBeyondGenerationBatchIsHandledWhileBusy() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        studio.busy = true
        let store = ControlStore(root: studio.library.root)
        let target = ControlRequest(modelID: "h3", prompt: "Cancel this queued generation")
        try store.writeRequest(target)
        for i in 1..<200 {
            try store.writeRequest(ControlRequest(modelID: "h3", prompt: "Queued generation \(i)"))
        }
        let cancellation = ControlRequest(id: UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")!, action: .cancel, targetID: target.id)
        try store.writeRequest(cancellation)
        XCTAssertEqual(try store.pendingRequestFiles().last?.lastPathComponent, store.requestURL(id: cancellation.id).lastPathComponent)
        studio.pollAgentControl()
        XCTAssertEqual(try store.status(id: target.id)?.state, "Cancelled")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.requestURL(id: target.id).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.requestURL(id: cancellation.id).path))
        XCTAssertTrue(studio.items.isEmpty)
        XCTAssertNil(studio.process)
    }

}
