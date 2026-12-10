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
    @discardableResult func delete(_ look: ProjectLook) -> Bool { persist(looks.filter { $0.id != look.id }) }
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
    @State private var baseline = ProjectLook.studi0
    @State private var search = ""
    @State private var applied = false
    @State private var deleteCandidate: ProjectLook?
    @State private var pendingLook: ProjectLook?
    @State private var pendingDismiss = false
    @State private var confirmDiscard = false
    @State private var modelPickerOpen = false
    private var dirty: Bool { draft != baseline }
    private var validName: Bool { !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var visibleLooks: [ProjectLook] {
        store.looks.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }
    init(studio: Studio) {
        self.studio = studio
        _store = StateObject(wrappedValue: ProjectLooksStore(root: studio.library.root))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: "paintpalette").font(.system(size: 24)).foregroundStyle(Studi0Theme.brand)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Project Looks").font(Studi0Theme.font(size: 24, weight: .medium))
                    Text("A consistent direction for every new idea.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { requestDismiss() }.keyboardShortcut(.cancelAction)
            }.padding(24)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text("YOUR LOOKS").font(Studi0Theme.font(size: 10, weight: .semibold)); Spacer(); Text("\(store.looks.count)").foregroundStyle(.secondary) }
                    Studi0Field(placeholder: "Find a look", text: $search)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(visibleLooks) { look in
                                Button { requestLook(look) } label: {
                                    HStack(spacing: 9) {
                                        Image(systemName: "paintpalette").foregroundStyle(draft.id == look.id ? Studi0Theme.brand : .secondary)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(look.name).font(Studi0Theme.font(size: 12, weight: .medium)).lineLimit(2)
                                            Text(look.palette.isEmpty ? "Custom direction" : look.palette).font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary).lineLimit(2)
                                        }
                                        Spacer(minLength: 0)
                                        if draft.id == look.id { Image(systemName: "checkmark").foregroundStyle(Studi0Theme.brand) }
                                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(draft.id == look.id ? Studi0Theme.brand.opacity(0.10) : Studi0Theme.card)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }.buttonStyle(.plain)
                            }
                            if visibleLooks.isEmpty { Text(search.isEmpty ? "Create your first look." : "No matching looks.").foregroundStyle(.secondary).padding(.vertical, 12) }
                        }.frame(maxWidth: .infinity).background(OverlayScrollTreatment())
                    }
                    Button("New look", systemImage: "plus") { requestLook(ProjectLook()) }
                }.padding(18).frame(width: 220).frame(maxHeight: .infinity).background(Studi0Theme.sidebar)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            Text("VISUAL IDENTITY").font(Studi0Theme.font(size: 10, weight: .semibold)).foregroundStyle(Studi0Theme.brand)
                            Spacer()
                            if dirty { Text("Unsaved changes").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary) }
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            field("Look name", placeholder: "Name this direction", text: $draft.name)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Visual direction").foregroundStyle(.secondary)
                                TextEditor(text: $draft.guidance).scrollContentBackground(.hidden).font(Studi0Theme.font(size: 12))
                                    .frame(minHeight: 88).padding(8).background(Studi0Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.1)))
                            }
                            field("Palette", placeholder: "Colors, materials and light", text: $draft.palette)
                            field("Avoid", placeholder: "Unwanted details or styles", text: $draft.avoid)
                            HStack {
                                Text("Preferred model").foregroundStyle(.secondary)
                                Spacer()
                                preferredModelPicker
                            }
                        }.padding(16).background(Studi0Theme.card).clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 12) {
                            HStack { Label("Reference images", systemImage: "photo.on.rectangle").font(Studi0Theme.font(size: 13, weight: .medium)); Spacer(); Text("\(draft.referencePaths.count)").foregroundStyle(.secondary) }
                            Text("The primary image becomes your composer reference. Use a model that accepts images.").font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary)
                            ForEach(Array(draft.referencePaths.enumerated()), id: \.element) { index, path in
                                referenceRow(path, primary: index == 0)
                            }
                            if draft.referencePaths.isEmpty { Text("Add an approved result or an image from your Mac.").foregroundStyle(.secondary).padding(.vertical, 6) }
                            HStack {
                                Button("Add images…", systemImage: "plus") { addReference() }
                                Button("Use selected result", systemImage: "photo") { addCurrent() }.disabled(studio.current?.mediaKind != .image || studio.current?.output.isEmpty != false)
                            }.disabled(!store.healthy)
                        }.padding(16).background(Studi0Theme.card).clipShape(RoundedRectangle(cornerRadius: 12))
                        Text("Apply adds this direction and exclusions to your current prompt. It replaces the composer reference, or clears it when this look has none. Identity and composition can vary.").font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary)
                    }.padding(20).background(OverlayScrollTreatment())
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                if let error = store.error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(Studi0Theme.font(size: 11)).fixedSize(horizontal: false, vertical: true) }
                HStack {
                    Button("Delete look", systemImage: "trash", role: .destructive) { deleteCandidate = draft }.disabled(!store.looks.contains(where: { $0.id == draft.id }) || !store.healthy)
                    Spacer()
                    if applied { Label("Applied to composer", systemImage: "checkmark.circle").foregroundStyle(Studi0Theme.brand) }
                    Button("Save look") { save() }.disabled(!store.healthy || !validName)
                    Button("Save & apply", systemImage: "arrow.up.right") { if save() { apply() } }
                        .buttonStyle(Studi0ButtonStyle(prominent: true)).disabled(studio.busy || !store.healthy || !validName)
                }
            }.padding(18)
        }.frame(width: 880, height: 680).background(Studi0Theme.background)
            .font(Studi0Theme.font(size: 12)).tint(Studi0Theme.brand).buttonStyle(Studi0ButtonStyle())
            .interactiveDismissDisabled(dirty)
            .onAppear { load(store.looks.first ?? ProjectLook()) }
            .onChange(of: draft) { _, _ in applied = false }
            .confirmationDialog("Save changes to this look?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Save changes") { if save() { completePendingAction() } }.disabled(!validName || !store.healthy)
                Button("Discard changes", role: .destructive) { completePendingAction() }
                Button("Keep editing", role: .cancel) { pendingLook = nil; pendingDismiss = false }
            } message: { Text("Your edits will be lost if you leave without saving.") }
            .confirmationDialog("Delete this project look?", isPresented: Binding(get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } }), titleVisibility: .visible) {
                Button("Delete look", role: .destructive) {
                    if let look = deleteCandidate, store.delete(look) { load(store.looks.first ?? ProjectLook()) }
                    deleteCandidate = nil
                }
            } message: { Text("Saved generations and reference files remain available.") }
    }
    private var preferredModelName: String {
        draft.modelID.isEmpty ? "Keep current model" : studio.models.first(where: { $0.id == draft.modelID })?.name ?? "Unavailable saved model"
    }
    private var preferredModelPicker: some View {
        Button { modelPickerOpen.toggle() } label: {
            HStack(spacing: 9) {
                Image(systemName: "cpu").foregroundStyle(Studi0Theme.brand)
                Text(preferredModelName).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            }.padding(9).frame(width: 250, alignment: .leading)
                .background(Studi0Theme.background).clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Studi0Theme.brand.opacity(modelPickerOpen ? 0.5 : 0.16)))
        }.buttonStyle(.plain).accessibilityLabel("Preferred model").accessibilityValue(preferredModelName)
            .popover(isPresented: $modelPickerOpen, arrowEdge: .trailing) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("PREFERRED MODEL").font(Studi0Theme.font(size: 10, weight: .semibold)).foregroundStyle(Studi0Theme.brand)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 5) {
                            preferredModelChoice(id: "", name: "Keep current model", detail: "Use whichever model is in the composer", icon: "arrow.triangle.branch")
                            Divider().padding(.vertical, 5)
                            ForEach(studio.models) { model in
                                preferredModelChoice(id: model.id, name: model.name, detail: model.isVideo ? "Video model" : "Image model", icon: model.isVideo ? "film" : "photo")
                            }
                            if !draft.modelID.isEmpty && !studio.models.contains(where: { $0.id == draft.modelID }) {
                                Label("Saved model unavailable. Choose another model or keep the current one.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange).padding(8)
                            }
                        }.background(OverlayScrollTreatment())
                    }.frame(maxHeight: 320)
                    Text("Click to pick. Click the selected choice again or outside to close.").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                }.padding(16).frame(width: 330).background(Studi0Theme.card)
                    .font(Studi0Theme.font(size: 12)).preferredColorScheme(.dark)
                    .onExitCommand { modelPickerOpen = false }
            }
    }
    private func preferredModelChoice(id: String, name: String, detail: String, icon: String) -> some View {
        Button {
            if draft.modelID == id { modelPickerOpen = false } else { draft.modelID = id }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(Studi0Theme.brand).frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(Studi0Theme.font(size: 12, weight: .medium))
                    Text(detail).font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "checkmark").foregroundStyle(Studi0Theme.brand).opacity(draft.modelID == id ? 1 : 0)
            }.padding(9).frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                .background(Studi0Theme.brand.opacity(draft.modelID == id ? 0.1 : 0)).clipShape(RoundedRectangle(cornerRadius: 7))
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(Studi0ButtonStyle()).accessibilityAddTraits(draft.modelID == id ? .isSelected : [])
            .accessibilityHint("Select immediately. Click the selected choice again to close.")
    }
    private func field(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) { Text(title).foregroundStyle(.secondary); Studi0Field(placeholder: placeholder, text: text) }
    }
    private func referenceRow(_ path: String, primary: Bool) -> some View {
        HStack(spacing: 10) {
            Group {
                if let image = NSImage(contentsOfFile: path) { Image(nsImage: image).resizable().scaledToFit() }
                else { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) }
            }.frame(width: 58, height: 48).background(Studi0Theme.background).clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 3) {
                Text(URL(fileURLWithPath: path).lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(NSImage(contentsOfFile: path) == nil ? "Missing or unreadable image" : primary ? "Primary reference" : "Saved reference").font(Studi0Theme.font(size: 10)).foregroundStyle(primary ? Studi0Theme.brand : .secondary)
            }
            Spacer(minLength: 0)
            if !primary { Button("Make primary") { draft.referencePaths.removeAll { $0 == path }; draft.referencePaths.insert(path, at: 0) }.help("Use this image when applying the look") }
            Button { draft.referencePaths.removeAll { $0 == path } } label: { Image(systemName: "xmark") }.accessibilityLabel("Remove reference")
        }
    }
    private func load(_ look: ProjectLook) { draft = look; baseline = look; applied = false }
    private func requestLook(_ look: ProjectLook) {
        guard look.id != draft.id else { return }
        if dirty { pendingLook = look; pendingDismiss = false; confirmDiscard = true } else { load(look) }
    }
    private func requestDismiss() {
        if dirty { pendingLook = nil; pendingDismiss = true; confirmDiscard = true } else { dismiss() }
    }
    private func completePendingAction() {
        if pendingDismiss { dismiss() } else if let look = pendingLook { load(look) }
        pendingLook = nil; pendingDismiss = false
    }
    @discardableResult private func save() -> Bool {
        guard store.save(draft) else { return false }
        baseline = draft
        return true
    }
    private func addReference() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png, .jpeg, .webP, .tiff]; panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { for url in panel.urls { addImage(url) } }
    }
    private func addImage(_ url: URL) {
        guard NSImage(contentsOf: url) != nil else { store.error = "Choose a readable image file for this reference."; return }
        if let path = store.preserveReference(url, for: draft) { draft.referencePaths.append(path) }
    }
    private func addCurrent() {
        guard let job = studio.current, job.mediaKind == .image, !job.output.isEmpty else { return }
        addImage(URL(fileURLWithPath: job.output))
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
        if let reference = look.referencePaths.first, NSImage(contentsOfFile: reference) == nil {
            throw ProjectLookError.invalid("The primary reference is missing or unreadable. Remove it or choose another.")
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
