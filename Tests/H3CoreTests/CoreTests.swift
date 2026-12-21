import XCTest
@testable import H3Core

final class CoreTests: XCTestCase {
    func testLibraryLeasePreventsConcurrentWriters() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var first: LibraryLease? = try LibraryLease(root: root)
        XCTAssertNotNil(first)
        XCTAssertThrowsError(try LibraryLease(root: root))
        first = nil
        XCTAssertNoThrow(try LibraryLease(root: root))
    }
    func testArgumentsPreservePromptAsOneArgument() throws {
        let prompt = "A teapot; $(touch /tmp/never-run) 'quoted'\nwith sound"
        let job = Generation(prompt: prompt)
        try job.validate()
        let args = job.arguments(models: URL(fileURLWithPath: "/Volumes/Model Drive"), output: URL(fileURLWithPath: "/tmp/my output.webm"), ram: 16384, vram: 24576)
        XCTAssertEqual(args[args.firstIndex(of: "-p")! + 1], prompt)
        XCTAssertEqual(args[args.firstIndex(of: "-l")! + 1], "5")
        XCTAssertTrue(args.contains("/Volumes/Model Drive/adapters/pi_h3_4step_adapter/diffusion_pytorch_model.safetensors"))
    }
    func testBaseScheduleDoesNotUseAdapter() {
        let job = Generation(prompt: "Clouds", mode: "Base · 49 steps")
        let args = job.arguments(models: URL(fileURLWithPath: "/tmp"), output: URL(fileURLWithPath: "/tmp/x.webm"), ram: 16384, vram: 24576)
        XCTAssertFalse(args.contains("--lora")); XCTAssertEqual(args[args.firstIndex(of: "-l")! + 1], "50")
    }
    func testRejectsInvalidSettings() {
        XCTAssertThrowsError(try Generation(prompt: "  ").validate())
        XCTAssertThrowsError(try Generation(prompt: "Sky", width: 383).validate())
        XCTAssertThrowsError(try Generation(prompt: "Sky", frames: 2000).validate())
    }
    func testHistoryRoundTripAndCorruptionPreservesFile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LibraryStore(root: root)
        XCTAssertEqual(try store.load(), [])
        let job = Generation(prompt: "A red teapot", seed: 4294967295)
        try store.save([job]); XCTAssertEqual(try store.load(), [job])
        try Data("invalid json".utf8).write(to: store.index)
        XCTAssertThrowsError(try store.load()); XCTAssertEqual(try String(contentsOf: store.index, encoding: .utf8), "invalid json")
    }
    func testLegacyHistoryDecodesAsH3() throws {
        let original = Generation(prompt: "Original H3", mode: "Base · 49 steps")
        let encoded = try JSONEncoder().encode(original)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["modelID", "negativePrompt", "steps", "guidance", "fps", "inputImage"] { legacy.removeValue(forKey: key) }
        let restored = try JSONDecoder().decode(Generation.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertEqual(restored.modelID, "h3")
        XCTAssertEqual(restored.steps, 49)
        XCTAssertEqual(restored.mediaKind, .video)
        XCTAssertEqual(restored.output, original.output)
    }
    func testModelCatalogHasEightDrawThingsRecipesAndBothOtherBackends() {
        XCTAssertEqual(ModelCatalog.builtIn.filter { $0.backend == .drawThings }.count, 8)
        XCTAssertEqual(ModelCatalog.model(id: "ltx25-fast"), ModelCatalog.ltx25)
        XCTAssertEqual(ModelCatalog.model(id: "h3"), ModelCatalog.h3)
        XCTAssertEqual(Set(ModelCatalog.all.map(\.id)).count, ModelCatalog.all.count)
        XCTAssertEqual(ModelCatalog.all.filter { $0.mediaKind == .image }.count, 5)
        for model in ModelCatalog.all {
            let job = Generation(prompt: "A test scene", width: model.defaultWidth, height: model.defaultHeight, frames: model.defaultFrames, modelID: model.id, steps: model.defaultSteps, guidance: model.defaultGuidance, fps: model.fps)
            XCTAssertNoThrow(try job.validate(), model.name)
        }
    }
    func testFrameConstraintsFollowSelectedVideoModel() {
        XCTAssertThrowsError(try Generation(prompt: "Sky", frames: 50, modelID: "ltx23-distilled").validate())
        XCTAssertNoThrow(try Generation(prompt: "Sky", frames: 49, modelID: "ltx23-distilled").validate())
        XCTAssertThrowsError(try Generation(prompt: "Sky", frames: 50, modelID: "wan22-ti2v").validate())
        XCTAssertNoThrow(try Generation(prompt: "Sky", frames: 53, modelID: "wan22-ti2v").validate())
        XCTAssertThrowsError(try Generation(prompt: "Sky", modelID: "unavailable").validate())
    }
    func testDurationPresetsStayWithinEachVideoModelGrid() throws {
        for model in ModelCatalog.builtIn.filter(\.isVideo) {
            XCTAssertTrue(model.framePresets.contains(model.defaultFrames), model.id)
            for frames in model.framePresets {
                let request = ControlRequest(modelID: model.id, prompt: "A shoreline", frames: frames)
                XCTAssertNoThrow(try request.generation(), "\(model.id): \(frames)")
            }
        }
        let ltx = ModelCatalog.ltx25
        XCTAssertEqual(ltx.framePresets.last, 481)
        XCTAssertEqual(GenerationPresets.durationLabel(481, modelID: ltx.id, fps: ltx.fps), "20 s")
        XCTAssertEqual(GenerationPresets.extensionFrames(seconds: 10, fps: 24), 240)
        XCTAssertEqual(GenerationPresets.extensionFrames(seconds: 10, fps: 25), 256)
    }

    func testExtensionRequestNeedsALocalClipAndSupportedDuration() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clip = folder.appendingPathComponent("preview.mp4")
        try Data().write(to: clip)
        let extensionRequest = ControlRequest(modelID: ModelCatalog.ltx25.id, prompt: "Camera keeps moving",
                                             inputVideo: clip.path, extendSeconds: 10)
        let bytes = try JSONEncoder().encode(extensionRequest)
        let decoded = try JSONDecoder().decode(ControlRequest.self, from: bytes)
        let job = try decoded.generation()
        XCTAssertEqual(job.inputVideo, clip.path)
        XCTAssertEqual(job.extendSeconds, 10)
        XCTAssertEqual(try JSONDecoder().decode(Generation.self, from: JSONEncoder().encode(job)), job)

        for request in [
            ControlRequest(modelID: "h3", prompt: "Sky", inputVideo: clip.path, extendSeconds: 10),
            ControlRequest(modelID: ModelCatalog.ltx25.id, prompt: "Sky", extendSeconds: 10),
            ControlRequest(modelID: ModelCatalog.ltx25.id, prompt: "Sky", inputVideo: clip.path, extendSeconds: 30),
            ControlRequest(modelID: ModelCatalog.ltx25.id, prompt: "Sky", inputVideo: "preview.mp4", extendSeconds: 10),
        ] {
            XCTAssertThrowsError(try request.generation())
        }
    }

    func testImageHistoryPreservesModelAndSettings() throws {
        let image = Generation(prompt: "A print", width: 1024, height: 1024, frames: 1, modelID: "ernie-turbo", negativePrompt: "blurry", steps: 8, guidance: 1)
        XCTAssertNoThrow(try image.validate())
        XCTAssertEqual(image.mediaKind, .image)
        XCTAssertEqual(try JSONDecoder().decode(Generation.self, from: JSONEncoder().encode(image)), image)
    }

}
