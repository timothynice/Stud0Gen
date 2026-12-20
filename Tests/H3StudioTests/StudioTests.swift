import XCTest
import CryptoKit
import H3Core
@testable import Stud0GenApp

final class StudioTests: XCTestCase {
    @MainActor func fixture(runtime: String = "#!/bin/sh\nexit 7\n") throws -> (Studio, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Stud0GenTests-\(UUID())")
        let resources = root.appendingPathComponent("Resources")
        try FileManager.default.createDirectory(at: resources.appendingPathComponent("bin"), withIntermediateDirectories: true)
        let file: [[String: Any]] = [["path": "marker", "size": 2, "url": "https://example.com/not-used"]]
        try JSONSerialization.data(withJSONObject: file).write(to: resources.appendingPathComponent("models.json"))
        try Data("ok".utf8).write(to: root.appendingPathComponent("marker"))
        let executable = resources.appendingPathComponent("bin/h3-ncnn-vulkan")
        try Data(runtime.utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let preferences = UserDefaults(suiteName: "Stud0GenTests.\(UUID())")!
        preferences.set(root.path, forKey: "modelRoot"); preferences.set(true, forKey: "licensed")
        let studio = Studio(resources: resources, libraryRoot: root.appendingPathComponent("Library"), preferences: preferences, scratchReserveBytes: 0)
        return (studio, root)
    }
    @MainActor func waitUntil(_ condition: @escaping () -> Bool) async throws {
        for _ in 0..<150 { if condition() { return }; try await Task.sleep(nanoseconds: 100_000_000) }
        XCTFail("Timed out waiting for process state")
    }
    @MainActor func testReuseRestoresArchivedReferenceAfterLibraryMoves() throws {
        let (studio, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        var job = Generation(prompt: "Use the reference", modelID: "sdxl")
        let jobFolder = studio.library.root.appendingPathComponent("Generations/\(job.id.uuidString)")
        try FileManager.default.createDirectory(at: jobFolder, withIntermediateDirectories: true)
        let reference = jobFolder.appendingPathComponent("input.png")
        try Data([1, 2, 3]).write(to: reference)
        job.inputImage = root.appendingPathComponent("OldLibrary/input.png").path
        studio.reuse(job)
        XCTAssertEqual(studio.inputImage, reference.path)
        XCTAssertEqual(studio.prompt, job.prompt)
        studio.reuse(Generation(prompt: "Without a reference"))
        XCTAssertTrue(studio.inputImage.isEmpty)
    }
    @MainActor func testRuntimeProgressHandlesTerminalUpdatesAndFragments() throws {
        let (studio, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let job = Generation(prompt: "Progress test")
        studio.items = [job]; studio.activeID = job.id
        studio.append("Processing... [ ] 3  %\rSampling... 1 / 25 [ ] 1 %\r")
        XCTAssertEqual(studio.samplingProgress?.fraction, 1.0 / 25)
        studio.append("\u{001B}[2KSampling... 12 /")
        studio.append(" 25 [ ] 43 %")
        XCTAssertEqual(studio.samplingProgress?.fraction, 12.0 / 25)
        XCTAssertEqual(studio.active?.detail, "Sampling · step 12 of 25 · 48%")
        studio.append("\rFinishing... [█] 98 %\r")
        XCTAssertNil(studio.samplingProgress)
        XCTAssertEqual(studio.active?.detail, "Saving generated media")
        studio.append("DiT 3/4 130.12 s\n")
        XCTAssertEqual(studio.samplingProgress?.fraction, 0.75)
        studio.append("vae decode\n")
        XCTAssertNil(studio.samplingProgress)
        XCTAssertEqual(studio.active?.detail, "Decoding video & audio")
        studio.finish("Cancelled", "Test ended")
        XCTAssertNil(studio.samplingProgress)
    }
    @MainActor func testProcessFailureIsSavedAndCanRetry() async throws {
        let (studio, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        studio.start(); try await waitUntil { !studio.busy }
        XCTAssertNil(studio.error); XCTAssertEqual(studio.items.first?.state, "Failed")
        XCTAssertTrue(studio.items.first?.detail.contains("7") == true)
        studio.start(); try await waitUntil { !studio.busy }; XCTAssertEqual(studio.items.count, 2)
        XCTAssertEqual(try studio.library.load().first?.state, "Failed")
    }
    @MainActor func testCancellationDrainsLogsAndStopsOnlyChild() async throws {
        let (studio, root) = try fixture(runtime: "#!/bin/sh\necho 'DiT 1/4'\nexec /bin/sleep 30\n")
        defer { try? FileManager.default.removeItem(at: root) }
        studio.start(); XCTAssertTrue(studio.busy)
        try await waitUntil { !studio.logs.isEmpty || !studio.busy }
        studio.cancel(); try await waitUntil { !studio.busy }
        XCTAssertEqual(studio.items.first?.state, "Cancelled"); XCTAssertNil(studio.process)
        XCTAssertFalse(studio.logs.isEmpty)
    }
    @MainActor func testInterruptedRecoveryAndCorruptHistoryProtection() throws {
        let (studio, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        var job = Generation(prompt: "Sky"); job.state = "Generating"
        try studio.library.save([job])
        studio.lease = nil
        let recovered = Studio(resources: studio.resources, libraryRoot: studio.library.root, preferences: studio.preferences, scratchReserveBytes: 0)
        XCTAssertEqual(recovered.items.first?.state, "Interrupted")
        recovered.lease = nil
        try Data("corrupt".utf8).write(to: studio.library.index)
        let broken = Studio(resources: studio.resources, libraryRoot: studio.library.root, preferences: studio.preferences, scratchReserveBytes: 0)
        XCTAssertNotNil(broken.error); broken.start()
        XCTAssertEqual(try String(contentsOf: studio.library.index, encoding: .utf8), "corrupt")
    }
    @MainActor func testMissingModelsPreventLaunch() throws {
        let (studio, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.removeItem(at: root.appendingPathComponent("marker"))
        studio.start(); XCTAssertFalse(studio.busy); XCTAssertTrue(studio.items.isEmpty)
    }
    @MainActor func testResumedOfficialSmallFileDownloadAndHash() async throws {
        let (original, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        // Test real curl range resumption against an upstream file without downloading 128 GB again.
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let known = try Data(contentsOf: project.appendingPathComponent("Resources/h3-runtime-Apache-2.0.txt"))
        let expected = SHA256.hash(data: known).map { String(format: "%02x", $0) }.joined()
        let entry: [[String: Any]] = [["path": "upstream-license", "size": known.count, "sha256": expected, "url": "https://raw.githubusercontent.com/nihui/h3-ncnn-vulkan/999ff0f103dcb24936e283babb376a697807be1f/LICENSE"]]
        try JSONSerialization.data(withJSONObject: entry).write(to: original.resources.appendingPathComponent("models.json"))
        try known.prefix(128).write(to: root.appendingPathComponent("upstream-license.partial"))
        original.lease = nil
        let studio = Studio(resources: original.resources, libraryRoot: original.library.root, preferences: original.preferences, scratchReserveBytes: 0)
        studio.verifyModels(download: true); try await waitUntil { !studio.downloading }
        XCTAssertNil(studio.error); XCTAssertEqual(studio.downloadFraction, 1)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("upstream-license")), known)
    }
}
