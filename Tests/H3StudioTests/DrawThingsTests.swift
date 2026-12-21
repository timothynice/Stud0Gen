import XCTest
import AppKit
import H3Core
@testable import Stud0GenApp

final class DrawThingsTests: XCTestCase {
    func testFlux3ReferenceRecipeUsesFullSamplingStrength() throws {
        let flux = try XCTUnwrap(ModelCatalog.model(id: "flux3-klein"))
        XCTAssertEqual(flux.inputImageStrength, 1)
        XCTAssertTrue(flux.limitations.contains("1.0 strength"))
        let args = DrawThingsRunner.arguments(modelFile: flux.filename, models: URL(fileURLWithPath: "/tmp"), output: URL(fileURLWithPath: "/tmp/out.png"), prompt: "Turn the teapot blue", width: 1024, height: 1024, seed: 214, steps: flux.defaultSteps, guidance: flux.defaultGuidance, inputImage: "/tmp/reference.png", strength: flux.inputImageStrength)
        XCTAssertEqual(args[try XCTUnwrap(args.firstIndex(of: "--strength")) + 1], "1.0")
        XCTAssertEqual(args[try XCTUnwrap(args.firstIndex(of: "--steps")) + 1], "16")
    }
    func testArgumentsKeepUntrustedTextAndPathsLiteralAndForceLocalExecution() throws {
        let prompt = "A teapot; $(touch /tmp/never-run) 'quoted'\nwith text"
        let reference = "/tmp/reference image; $(never).png"
        let args = DrawThingsRunner.arguments(modelFile: "model.ckpt", models: URL(fileURLWithPath: "/tmp/model folder"), output: URL(fileURLWithPath: "/tmp/output folder/video.mp4"), prompt: prompt, negativePrompt: "blur; echo no", width: 512, height: 320, seed: UInt32.max, steps: 8, guidance: 1, frames: 49, inputImage: reference)
        func value(_ flag: String) throws -> String { args[try XCTUnwrap(args.firstIndex(of: flag)) + 1] }
        XCTAssertEqual(try value("--prompt"), prompt)
        XCTAssertEqual(try value("--negative-prompt"), "blur; echo no")
        XCTAssertEqual(try value("--image"), reference)
        XCTAssertEqual(try value("--models-dir"), "/tmp/model folder")
        XCTAssertEqual(try value("--frames"), "49")
        XCTAssertEqual(try value("--video-format"), "h264")
        XCTAssertTrue(args.contains("--local"))
        XCTAssertTrue(args.contains("--offline"))
        XCTAssertTrue(args.contains("--no-download-missing"))
        let imageArgs = DrawThingsRunner.arguments(modelFile: "image.ckpt", models: URL(fileURLWithPath: "/tmp"), output: URL(fileURLWithPath: "/tmp/out.png"), prompt: "Image", width: 1024, height: 1024, seed: 42, steps: 8, guidance: 1)
        XCTAssertFalse(imageArgs.contains("--frames"))
        XCTAssertFalse(imageArgs.contains("--video-format"))
        XCTAssertFalse(imageArgs.contains("--image"))
    }

    func testPrepareModelsLinksWeightsAndPreservesSourceDefinitions() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Stud0GenRunnerTests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let models = root.appendingPathComponent("source models")
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        let checkpoint = models.appendingPathComponent("test-model.ckpt")
        let weight = Data("original checkpoint".utf8)
        try weight.write(to: checkpoint)
        try Data("external tensor".utf8).write(to: models.appendingPathComponent("test-model.ckpt-tensordata"))
        let definition: [[String: Any]] = [["file": "test-model.ckpt", "name": "My local override", "version": "sdxl_base_v0.9"]]
        let custom = try JSONSerialization.data(withJSONObject: definition)
        try custom.write(to: models.appendingPathComponent("custom.json"))
        let destination = try DrawThingsRunner.prepareModels(models: models, jobFolder: root.appendingPathComponent("job"), metadataRoot: root.appendingPathComponent("testEngineMetadata"))
        XCTAssertNotEqual(destination, models)
        XCTAssertEqual(destination.appendingPathComponent("test-model.ckpt").resolvingSymlinksInPath(), checkpoint.resolvingSymlinksInPath())
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("test-model.ckpt")), weight)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.appendingPathComponent("test-model.ckpt-tensordata").path))
        let installed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: destination.appendingPathComponent("custom.json"))) as? [[String: Any]])
        XCTAssertEqual(installed.first { $0["file"] as? String == "test-model.ckpt" }?["name"] as? String, "My local override")
        XCTAssertEqual(try Data(contentsOf: models.appendingPathComponent("custom.json")), custom)
        XCTAssertEqual(try Data(contentsOf: checkpoint), weight)
        XCTAssertNoThrow(try DrawThingsRunner.prepareModels(models: models, jobFolder: root.appendingPathComponent("job"), metadataRoot: root.appendingPathComponent("testEngineMetadata")))
    }

    func testRecipeViewLinksOnlyRequiredWeightsAndTensorCompanions() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("RecipeRunnerTests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let models = root.appendingPathComponent("models")
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        for name in ["chosen.ckpt", "chosen.ckpt-tensordata", "encoder.ckpt", "unrelated.ckpt"] {
            try Data(name.utf8).write(to: models.appendingPathComponent(name))
        }
        let destination = try DrawThingsRunner.prepareModels(models: models, jobFolder: root.appendingPathComponent("job"), importedSpecification: Data("[]".utf8), requiredFiles: ["chosen.ckpt", "encoder.ckpt"])
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("chosen.ckpt-tensordata")), Data("chosen.ckpt-tensordata".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.appendingPathComponent("encoder.ckpt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.appendingPathComponent("unrelated.ckpt").path))
        XCTAssertNoThrow(try DrawThingsRunner.prepareModels(models: models, jobFolder: root.appendingPathComponent("job"), importedSpecification: Data("[]".utf8), requiredFiles: ["chosen.ckpt", "encoder.ckpt"]))
    }

    func testImportedModelUsesSavedSpecificationWithoutExternalMetadata() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ImportedRunnerTests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let models = root.appendingPathComponent("models")
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        try Data("checkpoint".utf8).write(to: models.appendingPathComponent("new.ckpt"))
        let specification: [[String: Any]] = [["file": "new.ckpt", "name": "Hugging Face import", "version": "v1"]]
        let snapshot = try JSONSerialization.data(withJSONObject: specification)
        let destination = try DrawThingsRunner.prepareModels(models: models, jobFolder: root.appendingPathComponent("job"), importedSpecification: snapshot, metadataRoot: root.appendingPathComponent("does-not-exist"))
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: destination.appendingPathComponent("custom.json"))) as? [[String: Any]])
        XCTAssertEqual(saved.first?["name"] as? String, "Hugging Face import")
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("new.ckpt")), Data("checkpoint".utf8))
    }

    @MainActor func testModelSelectionResetsSettingsAndReferenceImage() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        studio.inputImage = "/old/reference.png"
        studio.selectModel("ernie-turbo")
        XCTAssertEqual(studio.model.mediaKind, .image)
        XCTAssertEqual(studio.resolution, "1024 × 1024")
        XCTAssertEqual(studio.frames, 1)
        XCTAssertEqual(studio.steps, 8)
        XCTAssertEqual(studio.guidance, 1)
        XCTAssertEqual(studio.inputImage, "")
        studio.selectModel("ltx23-distilled")
        XCTAssertEqual(studio.model.mediaKind, .video)
        XCTAssertEqual(studio.frames, 49)
        XCTAssertEqual(studio.steps, 8)
    }

    @MainActor func testModelRemovalPersistsAndCannotEmptyPickerOrChangeDuringGeneration() throws {
        let (studio, root) = try StudioTests().fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        studio.selectModel("sdxl")
        studio.setModelVisible(studio.model, visible: false)
        XCTAssertFalse(studio.models.contains { $0.id == "sdxl" })
        XCTAssertNotEqual(studio.modelID, "sdxl")
        XCTAssertTrue(studio.preferences.stringArray(forKey: "hiddenModelIDs")!.contains("sdxl"))
        studio.busy = true
        let before = studio.models
        studio.setModelVisible(studio.model, visible: false)
        XCTAssertEqual(studio.models, before)
        studio.busy = false
        for choice in studio.models { studio.setModelVisible(choice, visible: false) }
        XCTAssertEqual(studio.models.count, 1)
        studio.setModelVisible(ModelCatalog.model(id: "sdxl")!, visible: true)
        XCTAssertTrue(studio.models.contains { $0.id == "sdxl" })
        studio.negativePrompt = "old exclusion"; studio.mode = "Base · 49 steps"
        studio.selectModel("flux2-klein")
        XCTAssertEqual(studio.negativePrompt, "")
        studio.selectModel("h3")
        XCTAssertEqual(studio.mode, "Fast · 4 steps")
    }

    @MainActor func testFakeImageRuntimeCompletesAndPersistsPosterWithoutVideoConversion() async throws {
        let helper = StudioTests()
        let (studio, root) = try helper.fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("fixture.png")
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: source)
        var job = Generation(prompt: "Fixture", width: 1024, height: 1024, frames: 1, modelID: "ernie-turbo", steps: 8)
        job.output = root.appendingPathComponent("result.png").path
        job.preview = job.output
        job.thumbnail = root.appendingPathComponent("poster.jpg").path
        job.state = "Generating"
        studio.items = [job]; studio.activeID = job.id; studio.selected = job.id; studio.busy = true
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/cp")
        task.arguments = [source.path, job.output]
        studio.process = task
        studio.launch(task) { code in studio.generationExited(code) }
        try await helper.waitUntil { !studio.busy }
        XCTAssertEqual(studio.items.first?.state, "Completed")
        XCTAssertNotNil(NSImage(contentsOfFile: job.thumbnail))
        XCTAssertEqual(studio.items.first?.preview, job.output)
        XCTAssertEqual(try studio.library.load().first?.modelID, "ernie-turbo")
        XCTAssertEqual(try studio.library.load().first?.state, "Completed")
        XCTAssertNil(studio.process)
    }
}
