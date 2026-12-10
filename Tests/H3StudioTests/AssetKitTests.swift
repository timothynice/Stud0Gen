import XCTest
import H3Core
@testable import Stud0GenApp

final class AssetKitTests: XCTestCase {
    func testEveryTemplateMakesValidDistinctRequestsAndHonorsModelCapabilities() throws {
        for template in AssetKitTemplate.allCases {
            for model in ModelCatalog.builtIn where model.mediaKind == .image {
                let assets = template.assets(brief: "Amber glass", model: model, reference: "", negative: "watermarks", seed: UInt32.max)
                XCTAssertEqual(assets.count, 3)
                XCTAssertEqual(Set(assets.map(\.id)).count, 3)
                XCTAssertEqual(Set(assets.map(\.name)).count, 3)
                for asset in assets {
                    try asset.request.validate()
                    XCTAssertTrue(asset.request.prompt.contains("Amber glass"))
                    XCTAssertTrue(asset.request.prompt.contains("No text"))
                    XCTAssertEqual(asset.request.negativePrompt, model.supportsNegativePrompt ? "watermarks" : "")
                }
            }
        }
    }
    @MainActor func testPersistenceAndCorruptionPreservation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let model = try XCTUnwrap(ModelCatalog.model(id: "sdxl"))
        let run = AssetKitRun(title: "Website", brief: "A brief", assets: AssetKitTemplate.website.assets(brief: "A brief", model: model, reference: "", negative: "", seed: 1))
        let store = AssetKitStore(root: root)
        XCTAssertTrue(store.add(run))
        XCTAssertEqual(AssetKitStore(root: root).runs.first?.assets.map(\.id), run.assets.map(\.id))
        let file = root.appendingPathComponent("asset-kits.json")
        let corrupt = Data("corrupt".utf8); try corrupt.write(to: file)
        XCTAssertFalse(AssetKitStore(root: root).add(run))
        XCTAssertEqual(try Data(contentsOf: file), corrupt)
    }
    @MainActor func testPendingAndRejectedReceiptsRemainVisible() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = AssetKitStore(root: root)
        let control = ControlStore(root: root)
        let request = ControlRequest(modelID: "sdxl", prompt: "Kit asset")
        let asset = KitAsset(name: "hero", request: try request.generation())
        XCTAssertEqual(store.state(for: asset, items: []), "Not queued")
        try control.writeRequest(request)
        XCTAssertEqual(store.state(for: asset, items: []), "Queued")
        try control.removeRequest(id: request.id)
        try control.writeStatus(ControlStatus(id: request.id, state: "Rejected", detail: "Missing engine"))
        XCTAssertEqual(store.state(for: asset, items: []), "Rejected")
    }
    @MainActor func testExportCopiesOnlyCompletedAssetsWithPortableManifestAndReference() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("original.png")
        let reference = root.appendingPathComponent("input.png")
        try Data([1, 2, 3]).write(to: source); try Data([4, 5]).write(to: reference)
        var job = Generation(prompt: "Hero", modelID: "sdxl", inputImage: reference.path)
        job.state = "Completed"; job.output = source.path
        let missing = KitAsset(name: "pending", request: Generation(prompt: "Pending", modelID: "sdxl"))
        let run = AssetKitRun(title: "Website", brief: "Brief", assets: [KitAsset(name: "hero", request: job), missing])
        let destination = root.appendingPathComponent("export")
        try AssetKitStore(root: root).export(run, items: [job], to: destination)
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("hero.png")), Data([1, 2, 3]))
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: destination.appendingPathComponent("manifest.json"))) as? [String: Any])
        let assets = try XCTUnwrap(manifest["assets"] as? [[String: Any]])
        XCTAssertEqual(assets.count, 1)
        let generation = try XCTUnwrap(assets[0]["generation"] as? [String: Any])
        XCTAssertEqual(generation["output"] as? String, "hero.png")
        let exportedReference = try XCTUnwrap(generation["inputImage"] as? String)
        XCTAssertFalse(exportedReference.hasPrefix("/"))
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent(exportedReference)), Data([4, 5]))
    }
    @MainActor func testExportRejectsMissingOutputsAndClearsUnavailableReference() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let output = root.appendingPathComponent("hero.png")
        var job = Generation(prompt: "Hero", modelID: "sdxl", inputImage: root.appendingPathComponent("missing-private-reference.png").path)
        job.state = "Completed"; job.output = output.path
        let run = AssetKitRun(title: "Website", brief: "Brief", assets: [KitAsset(name: "hero", request: job)])
        let store = AssetKitStore(root: root)
        let destination = root.appendingPathComponent("export")
        XCTAssertThrowsError(try store.export(run, items: [job], to: destination))
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        try Data([1, 2, 3]).write(to: output)
        try store.export(run, items: [job], to: destination)
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: destination.appendingPathComponent("manifest.json"))) as? [String: Any])
        let assets = try XCTUnwrap(manifest["assets"] as? [[String: Any]])
        let generation = try XCTUnwrap(assets.first?["generation"] as? [String: Any])
        XCTAssertEqual(generation["inputImage"] as? String, "")
    }

}
