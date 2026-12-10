import XCTest
@testable import Stud0GenApp

final class ProjectLooksTests: XCTestCase {
    @MainActor func testLookAndReferenceSurviveOriginalRemoval() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source.png")
        let bytes = Data([1, 2, 3]); try bytes.write(to: source)
        let store = ProjectLooksStore(root: root)
        var look = ProjectLook.studi0
        look.referencePaths = [try XCTUnwrap(store.preserveReference(source, for: look))]
        XCTAssertTrue(store.save(look))
        try FileManager.default.removeItem(at: source)
        let restored = ProjectLooksStore(root: root)
        XCTAssertEqual(restored.looks.first, look)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: look.referencePaths[0])), bytes)
        restored.delete(look)
        XCTAssertTrue(ProjectLooksStore(root: root).looks.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: look.referencePaths[0]))
    }
    @MainActor func testCorruptIndexCannotBeOverwritten() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let index = root.appendingPathComponent("project-looks.json")
        let corrupt = Data("invalid look data".utf8); try corrupt.write(to: index)
        let store = ProjectLooksStore(root: root)
        XCTAssertFalse(store.healthy)
        XCTAssertFalse(store.save(.studi0))
        XCTAssertEqual(try Data(contentsOf: index), corrupt)
    }
    @MainActor func testApplyIsIdempotentAndMissingReferenceDoesNotChangeComposer() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        studio.selectModel("sdxl")
        studio.prompt = "Original subject"
        studio.inputImage = root.appendingPathComponent("old-look.png").path
        var look = ProjectLook.studi0
        look.avoid = "watermarks"
        try studio.applyProjectLook(look)
        XCTAssertTrue(studio.prompt.contains("Original subject"))
        XCTAssertTrue(studio.inputImage.isEmpty, "A look without references clears the previous look’s reference")
        XCTAssertTrue(studio.prompt.contains(look.promptSuffix))
        XCTAssertEqual(studio.negativePrompt, "watermarks")
        let applied = studio.prompt
        try studio.applyProjectLook(look)
        XCTAssertEqual(studio.prompt, applied)
        XCTAssertEqual(studio.negativePrompt, "watermarks")
        look.referencePaths = [root.appendingPathComponent("missing.png").path]
        look.modelID = "flux2-klein"
        XCTAssertThrowsError(try studio.applyProjectLook(look))
        XCTAssertEqual(studio.modelID, "sdxl")
        XCTAssertEqual(studio.prompt, applied)
    }
    @MainActor func testUnreadableReferenceDoesNotChangeComposer() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { studio.controlTimer?.invalidate(); try? FileManager.default.removeItem(at: root) }
        studio.selectModel("sdxl")
        studio.prompt = "Original subject"
        studio.inputImage = "original.png"
        let reference = root.appendingPathComponent("invalid.png")
        try Data("not an image".utf8).write(to: reference)
        var look = ProjectLook.studi0
        look.modelID = "flux2-klein"
        look.referencePaths = [reference.path]
        XCTAssertThrowsError(try studio.applyProjectLook(look))
        XCTAssertEqual(studio.modelID, "sdxl")
        XCTAssertEqual(studio.prompt, "Original subject")
        XCTAssertEqual(studio.inputImage, "original.png")
    }
    @MainActor func testFailedDeleteRetainsStoredLook() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectLooksStore(root: root)
        let original = store.looks
        try FileManager.default.createDirectory(at: store.index, withIntermediateDirectories: true)
        XCTAssertFalse(store.delete(.studi0))
        XCTAssertEqual(store.looks, original)
        XCTAssertNotNil(store.error)
    }

}
