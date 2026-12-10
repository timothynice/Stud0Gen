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
    var symbol: String {
        switch self { case .website: return "rectangle.3.group"; case .launch: return "sparkles.rectangle.stack"; case .game: return "gamecontroller" }
    }
    var summary: String {
        switch self { case .website: return "Desktop, mobile & editorial"; case .launch: return "Hero, screenshot & social"; case .game: return "Title, level & menu" }
    }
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
            guard run.assets.contains(where: { asset in items.contains { $0.id == asset.id && $0.state == "Completed" && FileManager.default.fileExists(atPath: $0.output) } }) else {
                throw H3Error.invalid("No completed files are available to export. Generate or restore an asset first.")
            }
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
                else { exported.inputImage = "" }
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
    @State private var modelPickerOpen = false
    @State private var feedback: String?
    init(studio: Studio) {
        self.studio = studio
        _store = StateObject(wrappedValue: AssetKitStore(root: studio.library.root))
    }
    var imageModels: [GenerationModel] { studio.models.filter { $0.mediaKind == .image } }
    var selectedModel: GenerationModel? { imageModels.first { $0.id == modelID } }
    private var readiness: String? {
        guard let model = selectedModel else { return "Add an image model in Model setup to create a kit." }
        guard studio.modelStatus(model) == "Installed" else { return "Install the missing files for \(model.name) in Model setup." }
        guard studio.engineAvailable else { return "Set up the local inference engine in Model setup." }
        guard UInt32(studio.seed) != nil else { return "Set a seed from 0 to 4,294,967,295 in the main composer." }
        if studio.downloading || studio.checking { return "Wait for model setup to finish before queueing a kit." }
        return nil
    }
    var body: some View {
        let _ = statusRefresh
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("CREATE / ASSET KITS").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(accent)
                    Text("One direction. A complete set.").font(Studi0Theme.font(size: 24, weight: .medium))
                    Text("Turn a shared brief into three compositions for your project.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(24)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        sectionTitle("01", "Choose your kit")
                        HStack(spacing: 8) {
                            ForEach(AssetKitTemplate.allCases) { choice in
                                Button { template = choice; feedback = nil } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Image(systemName: choice.symbol).foregroundStyle(template == choice ? accent : .secondary).font(.system(size: 19))
                                        Text(choice.rawValue).font(Studi0Theme.font(size: 11, weight: .medium))
                                    }.frame(maxWidth: .infinity, minHeight: 62, alignment: .leading).padding(10)
                                        .background(template == choice ? accent.opacity(0.08) : Studi0Theme.card)
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(template == choice ? accent.opacity(0.6) : .white.opacity(0.06)))
                                }.accessibilityAddTraits(template == choice ? .isSelected : [])
                            }
                        }
                        HStack {
                            sectionTitle("02", "Set the direction")
                            Spacer()
                            Button("Use current prompt") { brief = studio.prompt; if studio.model.mediaKind == .image { modelID = studio.modelID }; feedback = nil }.font(Studi0Theme.font(size: 10))
                        }
                        TextEditor(text: $brief).font(Studi0Theme.font(size: 12)).scrollContentBackground(.hidden)
                            .padding(8).frame(height: 110).background(Studi0Theme.sidebar)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .overlay(alignment: .topLeading) {
                                if brief.isEmpty { Text("Describe the subject, palette, mood and visual style…").foregroundStyle(.secondary).padding(13).allowsHitTesting(false) }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.1)))
                            .accessibilityLabel("Shared asset brief")
                        modelChoice
                        if let model = selectedModel {
                            HStack(spacing: 7) {
                                Image(systemName: "photo.on.rectangle")
                                Text(studio.inputImage.isEmpty ? "No reference image · add one in the composer" : model.supportsInputImage ? "Using the composer's reference image" : "This model uses your brief without a reference")
                            }.font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                        }
                        sectionTitle("03", "Your coordinated outputs")
                        VStack(spacing: 0) {
                            ForEach(template.specifications, id: \.0) { spec in
                                HStack(spacing: 10) {
                                    CanvasThumbnail(canvas: "\(spec.1) × \(spec.2)")
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(spec.0.replacingOccurrences(of: "-", with: " ").capitalized).font(Studi0Theme.font(size: 11, weight: .medium))
                                        Text("\(spec.1) × \(spec.2) · PNG").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }.padding(9)
                            }
                        }.background(Studi0Theme.card).clipShape(RoundedRectangle(cornerRadius: 10))
                        Text("Compositions are generated independently. Add exact text, logos and final layout in your design tool.").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                        if let message = readiness { Label(message, systemImage: "exclamationmark.circle").font(Studi0Theme.font(size: 11)).foregroundStyle(accent) }
                        Button { generate() } label: {
                            HStack { Image(systemName: "sparkles"); Text("Queue kit · 3 images"); Spacer(); Image(systemName: "arrow.right") }.padding(7)
                        }.buttonStyle(Studi0ButtonStyle(prominent: true))
                            .disabled(brief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || readiness != nil)
                        if let feedback { Text(feedback).font(Studi0Theme.font(size: 11)).foregroundStyle(accent) }
                        if let error = store.error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(Studi0Theme.font(size: 11)).textSelection(.enabled) }
                    }.padding(22).background(OverlayScrollTreatment())
                }.frame(maxWidth: .infinity)
                Divider()
                history.frame(width: 310).background(Studi0Theme.sidebar)
            }
        }.frame(width: 900, height: 790).background(Studi0Theme.background)
            .font(Studi0Theme.font(size: 12)).tint(accent).buttonStyle(Studi0ButtonStyle()).preferredColorScheme(.dark)
            .onReceive(statusTimer) { statusRefresh = $0 }
            .onAppear {
                if !imageModels.contains(where: { $0.id == modelID }), let first = imageModels.first { modelID = first.id }
                if brief.isEmpty { brief = studio.prompt }
            }
    }
    private var modelChoice: some View {
        Button { modelPickerOpen.toggle() } label: {
            HStack {
                Image(systemName: "cube").foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(selectedModel?.name ?? "Choose an image model").font(Studi0Theme.font(size: 12, weight: .medium))
                    Text(selectedModel.map { studio.modelStatus($0) } ?? "No image models available").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.padding(10).background(Studi0Theme.card).clipShape(RoundedRectangle(cornerRadius: 9))
        }.accessibilityLabel("Asset kit image model")
            .popover(isPresented: $modelPickerOpen) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(imageModels) { model in
                            Button {
                                if modelID == model.id { modelPickerOpen = false }
                                else { modelID = model.id; feedback = nil }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(model.name).font(Studi0Theme.font(size: 12, weight: .medium))
                                        Text(studio.modelStatus(model)).font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if modelID == model.id { Image(systemName: "checkmark").foregroundStyle(accent) }
                                }.padding(9).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(Studi0ButtonStyle())
                        }
                    }.padding(10).background(OverlayScrollTreatment())
                }.frame(width: 300, height: 300).background(Studi0Theme.card).preferredColorScheme(.dark)
            }
    }
    private var history: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("YOUR KITS").font(.system(size: 10, weight: .medium, design: .monospaced)); Spacer(); Text("\(store.runs.count)").foregroundStyle(accent) }.padding(.horizontal, 18).padding(.top, 22)
            if store.runs.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "square.stack.3d.up").font(.system(size: 28)).foregroundStyle(accent)
                    Text("Build your first set").font(Studi0Theme.font(size: 15, weight: .medium))
                    Text("Your kits and their progress stay here. Export completed artwork with its prompts and settings.").foregroundStyle(.secondary)
                }.padding(18)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(store.runs) { run in kitCard(run) }
                    }.padding(14).background(OverlayScrollTreatment())
                }
            }
        }
    }
    private func kitCard(_ run: AssetKitRun) -> some View {
        let completed = run.assets.filter { asset in studio.items.contains { $0.id == asset.id && $0.state == "Completed" && FileManager.default.fileExists(atPath: $0.output) } }.count
        return VStack(alignment: .leading, spacing: 10) {
            Text(run.title).font(Studi0Theme.font(size: 13, weight: .medium))
            HStack { Text(run.created, style: .date); Spacer(); Text("\(completed)/\(run.assets.count) ready").foregroundStyle(accent) }.font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
            Text(run.brief).font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary).lineLimit(2).help(run.brief)
            ForEach(run.assets) { asset in
                let state = store.state(for: asset, items: studio.items)
                VStack(alignment: .leading, spacing: 3) {
                    Text(asset.name.replacingOccurrences(of: "-", with: " ").capitalized).font(Studi0Theme.font(size: 11, weight: .medium))
                    HStack {
                        Text(state).foregroundStyle(state == "Completed" ? accent : .secondary)
                        Spacer()
                        if studio.items.contains(where: { $0.id == asset.id }) {
                            Button("View") { studio.selected = asset.id; dismiss() }
                        }
                        if ["Not queued", "Failed", "Rejected", "Cancelled", "Interrupted"].contains(state) {
                            Button("Retry") { retry(asset, run: run) }.disabled(studio.downloading || studio.checking)
                        }
                    }.font(Studi0Theme.font(size: 10))
                }
            }
            Divider()
            Button("Export \(completed) ready + manifest…", systemImage: "square.and.arrow.up") { store.export(run, items: studio.items) }.disabled(completed == 0).font(Studi0Theme.font(size: 10))
        }.padding(12).background(Studi0Theme.card).clipShape(RoundedRectangle(cornerRadius: 10))
    }
    private func sectionTitle(_ step: String, _ title: String) -> some View {
        HStack(spacing: 8) { Text(step).foregroundStyle(accent).font(.system(size: 10, weight: .medium, design: .monospaced)); Text(title).font(Studi0Theme.font(size: 12, weight: .medium)) }
    }
    func generate() {
        guard readiness == nil, let model = selectedModel, let seed = UInt32(studio.seed) else { return }
        let cleanBrief = brief.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBrief.isEmpty else { return }
        let assets = template.assets(brief: cleanBrief, model: model, reference: studio.inputImage, negative: studio.negativePrompt, seed: seed)
        let run = AssetKitRun(title: template.rawValue, brief: cleanBrief, assets: assets)
        guard store.add(run) else { return }
        if studio.enqueueGenerations(assets.map(\.request)) { feedback = "Kit queued. Follow all three images in Your kits." }
        else { store.error = studio.error ?? "The kit could not be queued. Check model setup, then retry its assets." }
    }
    func retry(_ asset: KitAsset, run: AssetKitRun) {
        guard ["Not queued", "Failed", "Rejected", "Cancelled", "Interrupted"].contains(store.state(for: asset, items: studio.items)) else { return }
        var request = asset.request; request.id = UUID(); request.state = "Queued"
        let replacement = KitAsset(name: asset.name, request: request)
        let retryRun = AssetKitRun(title: run.title + " · retry " + asset.name, brief: run.brief, assets: [replacement])
        guard store.add(retryRun) else { return }
        if !studio.enqueueGenerations([request]) { store.error = studio.error ?? "Could not queue this retry." }
    }
}
