import SwiftUI
import Combine
import H3Core

struct KitAsset: Codable, Identifiable {
    var id: UUID
    var name: String
    var request: Generation
    init(name: String, request: Generation) { self.id = request.id; self.name = name; self.request = request }
}
struct AssetKitRun: Codable, Identifiable {
    var id = UUID()
    var created = Date()
    var title: String
    var brief: String
    var assets: [KitAsset]
}
enum AssetKitTemplate: String, CaseIterable, Identifiable {
    case website = "Website", launch = "App launch", game = "Game backgrounds"
    var id: String { rawValue }
    var specifications: [(String, Int, Int, String)] {
        switch self {
        case .website: return [("hero-desktop", 1024, 576, "Wide website hero artwork, main subject on the right with quiet negative space on the left for a headline."), ("hero-mobile", 576, 1024, "Portrait website hero artwork, central subject with quiet space above for a headline."), ("supporting-art", 768, 768, "Square supporting editorial illustration, clear focal point and restrained detail.")]
        case .launch: return [("launch-hero", 1024, 576, "Cinematic app launch hero artwork with room for a headline."), ("screenshot-background", 576, 1024, "Subtle portrait abstract background for an app screenshot, generous quiet central area."), ("social-art", 1024, 1024, "Square promotional artwork with a striking central composition.")]
        case .game: return [("title-background", 1024, 576, "Wide game title screen background with quiet central space for interface elements."), ("level-background", 1024, 576, "Wide game environment background with a clear readable play area."), ("menu-background", 1024, 576, "Wide atmospheric game menu background, low contrast central region for readable controls.")]
        }
    }
    func assets(brief: String, model: GenerationModel, reference: String, negative: String, seed: UInt32) -> [KitAsset] {
        specifications.enumerated().map { index, spec in
            KitAsset(name: spec.0, request: Generation(prompt: brief + "\n\n" + spec.3 + " No text, lettering, logos or watermarks.", width: spec.1, height: spec.2, frames: 1, seed: seed &+ UInt32(index), mode: "Asset kit", modelID: model.id, negativePrompt: model.supportsNegativePrompt ? negative : "", steps: model.defaultSteps, guidance: model.defaultGuidance, fps: model.fps, inputImage: model.supportsInputImage ? reference : ""))
        }
    }
}

@MainActor final class AssetKitStore: ObservableObject {
    @Published var runs: [AssetKitRun] = []
    @Published var error: String?
    private let file: URL
    private var healthy = true
    init(root: URL) {
        file = root.appendingPathComponent("asset-kits.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { runs = try JSONDecoder().decode([AssetKitRun].self, from: Data(contentsOf: file)) }
        catch { healthy = false; self.error = "Could not read asset kits. Existing records were preserved: \(error.localizedDescription)" }
    }
    @discardableResult func add(_ run: AssetKitRun) -> Bool {
        guard healthy else { return false }
        do {
            let updated = [run] + runs
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(updated).write(to: file, options: .atomic)
            runs = updated
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
    func state(for asset: KitAsset, items: [Generation]) -> String {
        if let item = items.first(where: { $0.id == asset.id }) { return item.state }
        return (try? ControlStore(root: file.deletingLastPathComponent()).status(id: asset.id))?.state ?? "Not queued"
    }
    func export(_ run: AssetKitRun, items: [Generation]) {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.message = "Choose a destination for this asset kit and its generation manifest."
        guard panel.runModal() == .OK, let parent = panel.url else { return }
        let folder = parent.appendingPathComponent("Stud0Gen-kit-" + run.id.uuidString, isDirectory: true)
        do {
            try export(run, items: items, to: folder)
            NSWorkspace.shared.open(folder)
        } catch { self.error = "Could not export kit: \(error.localizedDescription)" }
    }
    func export(_ run: AssetKitRun, items: [Generation], to folder: URL) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var manifest: [ExportAsset] = []
            for asset in run.assets {
                guard let job = items.first(where: { $0.id == asset.id }), job.state == "Completed", FileManager.default.fileExists(atPath: job.output) else { continue }
                let filename = asset.name + "." + URL(fileURLWithPath: job.output).pathExtension
                let target = folder.appendingPathComponent(filename)
                if !FileManager.default.fileExists(atPath: target.path) { try FileManager.default.copyItem(at: URL(fileURLWithPath: job.output), to: target) }
                var exported = job
                exported.output = filename; exported.preview = filename; exported.thumbnail = ""
                if !job.inputImage.isEmpty, FileManager.default.fileExists(atPath: job.inputImage) {
                    let reference = "reference-" + asset.id.uuidString + "." + URL(fileURLWithPath: job.inputImage).pathExtension
                    let destination = folder.appendingPathComponent(reference)
                    if !FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.copyItem(at: URL(fileURLWithPath: job.inputImage), to: destination) }
                    exported.inputImage = reference
                }
                manifest.append(ExportAsset(name: asset.name, file: filename, generation: exported))
            }
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(ExportManifest(title: run.title, brief: run.brief, created: run.created, assets: manifest)).write(to: folder.appendingPathComponent("manifest.json"), options: .atomic)
    }
    private struct ExportAsset: Codable { var name: String; var file: String; var generation: Generation }
    private struct ExportManifest: Codable { var title: String; var brief: String; var created: Date; var assets: [ExportAsset] }
}

struct AssetKitsPanel: View {
    @ObservedObject var studio: Studio
    @StateObject private var store: AssetKitStore
    @Environment(\.dismiss) private var dismiss
    @State private var statusRefresh = Date()
    private let statusTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    @State private var template = AssetKitTemplate.website
    @State private var brief = ""
    @State private var modelID = "flux2-klein"
    init(studio: Studio) {
        self.studio = studio
        _store = StateObject(wrappedValue: AssetKitStore(root: studio.library.root))
    }
    var imageModels: [GenerationModel] { studio.models.filter { $0.mediaKind == .image } }
    var selectedModel: GenerationModel? { imageModels.first { $0.id == modelID } }
    var body: some View {
        let _ = statusRefresh
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("Asset kits").font(.title2); Spacer(); Button("Done") { dismiss() } }
            Text("One brief, three coordinated assets. Review the direction in Explore first, then use its prompt and reference here.").foregroundStyle(.secondary)
            Picker("Kit", selection: $template) { ForEach(AssetKitTemplate.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
            Picker("Image model", selection: $modelID) { ForEach(imageModels) { Text($0.name + " · " + studio.modelStatus($0)).tag($0.id) } }
            TextEditor(text: $brief).frame(height: 90).overlay(RoundedRectangle(cornerRadius: 6).stroke(.secondary.opacity(0.25)))
            Button("Use current prompt and look") { brief = studio.prompt; if studio.model.mediaKind == .image { modelID = studio.modelID } }
            ForEach(template.specifications, id: \.0) { spec in
                HStack { Text(spec.0 + ".png").font(.system(.body, design: .monospaced)); Spacer(); Text("\(spec.1) × \(spec.2)").foregroundStyle(.secondary) }
            }
            Text("Uses the current reference image when supported. Layouts are independently generated compositions; add exact text and logos in your design tool.").font(.caption).foregroundStyle(.secondary)
            Button("Generate kit · 3 images") { generate() }.disabled(brief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedModel == nil || studio.downloading || studio.checking)
            if let error = store.error { Text(error).foregroundStyle(.red) }
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(store.runs) { run in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack { Text(run.title).font(.headline); Spacer(); Text(run.created, style: .date).font(.caption) }
                            ForEach(run.assets) { asset in
                                HStack {
                                    Text(asset.name)
                                    Spacer()
                                    Text(store.state(for: asset, items: studio.items)).foregroundStyle(.secondary)
                                    Button("View") { studio.selected = asset.id; dismiss() }.disabled(!studio.items.contains(where: { $0.id == asset.id }))
                                    Button("Retry") { retry(asset, run: run) }.disabled(["Queued", "Generating", "Converting"].contains(store.state(for: asset, items: studio.items)))
                                }.font(.caption)
                            }
                            Button("Export completed assets + manifest…") { store.export(run, items: studio.items) }.disabled(!run.assets.contains(where: { asset in studio.items.contains { $0.id == asset.id && $0.state == "Completed" } }))
                        }.padding(10).background(.white.opacity(0.04)).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }.padding(24).frame(width: 680, height: 700)
            .onReceive(statusTimer) { statusRefresh = $0 }
            .onAppear { if !imageModels.contains(where: { $0.id == modelID }), let first = imageModels.first { modelID = first.id }; if brief.isEmpty { brief = studio.prompt } }
    }
    func generate() {
        guard let model = selectedModel else { return }
        let assets = template.assets(brief: brief.trimmingCharacters(in: .whitespacesAndNewlines), model: model, reference: studio.inputImage, negative: studio.negativePrompt, seed: UInt32(studio.seed) ?? 42)
        let run = AssetKitRun(title: template.rawValue, brief: brief, assets: assets)
        guard store.add(run) else { return }
        _ = studio.enqueueGenerations(assets.map(\.request))
    }
    func retry(_ asset: KitAsset, run: AssetKitRun) {
        var request = asset.request; request.id = UUID(); request.state = "Queued"
        let replacement = KitAsset(name: asset.name, request: request)
        let retryRun = AssetKitRun(title: run.title + " · retry " + asset.name, brief: run.brief, assets: [replacement])
        guard store.add(retryRun) else { return }
        _ = studio.enqueueGenerations([request])
    }
}
