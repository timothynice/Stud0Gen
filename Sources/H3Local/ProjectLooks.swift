import SwiftUI
import UniformTypeIdentifiers

struct ProjectLook: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = "New project"
    var guidance = ""
    var palette = ""
    var avoid = ""
    var modelID = ""
    var referencePaths: [String] = []

    static var studi0: ProjectLook {
        var look = ProjectLook()
        look.id = UUID(uuidString: "9B560475-8A70-4B91-83B3-AB2CFE61D041")!
        look.name = "Studi0"
        look.guidance = "Elegant, restrained visual design. Dark slate architectural surfaces, clean composition, warm cinematic light, generous negative space."
        look.palette = "Dark slate, white, soft yellow accent"
        return look
    }
    var promptSuffix: String {
        [guidance, palette.isEmpty ? "" : "Palette: \(palette)."].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

@MainActor final class ProjectLooksStore: ObservableObject {
    @Published private(set) var looks: [ProjectLook] = []
    @Published var error: String?
    private(set) var healthy = true
    let root: URL
    var index: URL { root.appendingPathComponent("project-looks.json") }
    init(root: URL) {
        self.root = root
        guard FileManager.default.fileExists(atPath: index.path) else { looks = [.studi0]; return }
        do { looks = try JSONDecoder().decode([ProjectLook].self, from: Data(contentsOf: index)) }
        catch { healthy = false; self.error = "Could not read project looks. Existing data was preserved: \(error.localizedDescription)" }
    }
    @discardableResult func save(_ look: ProjectLook) -> Bool {
        guard healthy else { return false }
        guard !look.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { error = "Give this project look a name."; return false }
        var next = looks
        if let i = next.firstIndex(where: { $0.id == look.id }) { next[i] = look } else { next.append(look) }
        return persist(next)
    }
    func delete(_ look: ProjectLook) { _ = persist(looks.filter { $0.id != look.id }) }
    private func persist(_ next: [ProjectLook]) -> Bool {
        guard healthy else { return false }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(next).write(to: index, options: .atomic)
            looks = next; error = nil; return true
        } catch { self.error = "Could not save project looks: \(error.localizedDescription)"; return false }
    }
    func preserveReference(_ source: URL, for look: ProjectLook) -> String? {
        guard healthy else { return nil }
        let folder = root.appendingPathComponent("ProjectReferences").appendingPathComponent(look.id.uuidString)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(source.pathExtension)
            try FileManager.default.copyItem(at: source, to: target)
            return target.path
        } catch { self.error = "Could not save reference: \(error.localizedDescription)"; return nil }
    }
}

struct ProjectLooksPanel: View {
    @ObservedObject var studio: Studio
    @StateObject private var store: ProjectLooksStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ProjectLook.studi0
    @State private var applied = false
    @State private var deleteCandidate: ProjectLook?
    init(studio: Studio) {
        self.studio = studio
        _store = StateObject(wrappedValue: ProjectLooksStore(root: studio.library.root))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Project Looks").font(Studi0Theme.font(size: 22, weight: .medium))
                Spacer()
                Button("Done") { dismiss() }
            }
            Text("Save a visual direction, then apply it to your current idea. References guide a look; identity and composition can vary.").font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(store.looks) { look in
                                Button { draft = look; applied = false } label: {
                                    Text(look.name).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                                        .background(draft.id == look.id ? Studi0Theme.brand.opacity(0.12) : .clear).clipShape(RoundedRectangle(cornerRadius: 6))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Button("New look", systemImage: "plus") { draft = ProjectLook(); applied = false }
                }.frame(width: 170)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Project name", text: $draft.name)
                        Text("Visual direction").font(.caption).foregroundStyle(.secondary)
                        TextEditor(text: $draft.guidance).frame(height: 80)
                        TextField("Palette", text: $draft.palette)
                        TextField("Things to avoid", text: $draft.avoid)
                        HStack {
                            Text("Preferred model")
                            Picker("Preferred model", selection: $draft.modelID) {
                                Text("Keep current model").tag("")
                                ForEach(studio.models) { model in Text(model.name).tag(model.id) }
                                if !draft.modelID.isEmpty && !studio.models.contains(where: { $0.id == draft.modelID }) { Text("Unavailable saved model").tag(draft.modelID) }
                            }.labelsHidden()
                        }
                        Text("Approved references · first image is used when applying").font(.caption).foregroundStyle(.secondary)
                        ForEach(draft.referencePaths, id: \.self) { path in
                            HStack {
                                if let image = NSImage(contentsOfFile: path) { Image(nsImage: image).resizable().scaledToFit().frame(width: 48, height: 40) }
                                Text(URL(fileURLWithPath: path).lastPathComponent).lineLimit(1)
                                Spacer()
                                Button("Remove") { draft.referencePaths.removeAll { $0 == path } }
                            }
                        }
                        HStack {
                            Button("Add reference…") { addReference() }
                            Button("Add selected result") { addCurrent() }.disabled(studio.current?.mediaKind != .image || studio.current?.output.isEmpty != false)
                        }
                        Text("Applying appends direction to your prompt, adds exclusions on supported models, and replaces the current reference with this look’s first saved image (or clears it). Save a look before switching projects.").font(.caption).foregroundStyle(.secondary)
                    }.textFieldStyle(.roundedBorder).padding(.trailing, 12)
                }
            }
            if let error = store.error { Text(error).foregroundStyle(.red).font(.caption) }
            HStack {
                Button("Delete look", role: .destructive) { deleteCandidate = draft }.disabled(!store.looks.contains(where: { $0.id == draft.id }) || !store.healthy)
                Spacer()
                if applied { Text("Applied to composer").font(.caption).foregroundStyle(Studi0Theme.brand) }
                Button("Save look") { _ = store.save(draft) }.disabled(!store.healthy)
                Button("Save & apply") { if store.save(draft) { apply() } }.disabled(studio.busy || !store.healthy)
            }
        }.padding(24).frame(width: 760, height: 570).background(Studi0Theme.background)
            .onAppear { if let first = store.looks.first { draft = first } }
            .confirmationDialog("Delete this project look? Saved generation history and reference files remain available.", isPresented: Binding(get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } })) {
                Button("Delete look", role: .destructive) { if let look = deleteCandidate { store.delete(look); draft = store.looks.first ?? ProjectLook() }; deleteCandidate = nil }
            }
    }
    private func addReference() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png, .jpeg, .webP, .tiff]; panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { for url in panel.urls { if let path = store.preserveReference(url, for: draft) { draft.referencePaths.append(path) } } }
    }
    private func addCurrent() {
        guard let job = studio.current, job.mediaKind == .image, !job.output.isEmpty else { return }
        if let path = store.preserveReference(URL(fileURLWithPath: job.output), for: draft) { draft.referencePaths.append(path) }
    }
    private func apply() {
        do {
            try studio.applyProjectLook(draft)
            store.error = !draft.referencePaths.isEmpty && !studio.model.supportsInputImage ? "Look applied. This model does not accept reference images." : nil
            applied = true
        } catch { store.error = error.localizedDescription }
    }
}

extension Studio {
    func applyProjectLook(_ look: ProjectLook) throws {
        if !look.modelID.isEmpty && !models.contains(where: { $0.id == look.modelID }) {
            throw ProjectLookError.invalid("Choose an available preferred model before applying.")
        }
        if let reference = look.referencePaths.first, !FileManager.default.fileExists(atPath: reference) {
            throw ProjectLookError.invalid("The first reference is missing. Remove it or choose another.")
        }
        guard !busy else { throw ProjectLookError.invalid("Wait for the current generation before applying a look.") }
        if !look.modelID.isEmpty && modelID != look.modelID { selectModel(look.modelID) }
        let suffix = look.promptSuffix
        if !suffix.isEmpty && !prompt.contains(suffix) { prompt += "\n\n" + suffix }
        if !look.avoid.isEmpty {
            if model.supportsNegativePrompt {
                if !negativePrompt.contains(look.avoid) { negativePrompt = [negativePrompt, look.avoid].filter { !$0.isEmpty }.joined(separator: ", ") }
            } else {
                let exclusion = "Avoid: \(look.avoid)."
                if !prompt.contains(exclusion) { prompt += "\n" + exclusion }
            }
        }
        inputImage = model.supportsInputImage ? (look.referencePaths.first ?? "") : ""
    }
}

private enum ProjectLookError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}
