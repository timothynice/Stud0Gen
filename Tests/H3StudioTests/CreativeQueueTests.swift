import XCTest
import H3Core
@testable import Stud0GenApp

final class CreativeQueueTests: XCTestCase {
    @MainActor func testBatchValidationDoesNotLeavePartialQueue() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        studio.busy = true
        let first = Generation(prompt: "A valid concept", modelID: "h3")
        let invalid = Generation(prompt: "", modelID: "h3")
        XCTAssertFalse(studio.enqueueGenerations([first, invalid]))
        XCTAssertTrue(try ControlStore(root: studio.library.root).pendingRequestFiles().isEmpty)
    }
    @MainActor func testBatchRetainsIDsWhileEngineIsBusy() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        studio.busy = true
        let jobs = [Generation(prompt: "Concept one", modelID: "h3"), Generation(prompt: "Concept two", modelID: "h3")]
        XCTAssertTrue(studio.enqueueGenerations(jobs))
        let store = ControlStore(root: studio.library.root)
        XCTAssertEqual(try store.pendingRequestFiles().count, 2)
        for job in jobs { XCTAssertEqual(try store.readRequest(at: store.requestURL(id: job.id)).id, job.id) }
        XCTAssertNil(studio.process)
    }
}
