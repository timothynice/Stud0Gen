import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ReachKit

struct StudioView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var showConnection: Bool
    @State private var showModels = false
    @State private var showSettings = false
    @State private var showFiles = false
    @State private var showPhotos = false
    @State private var choosingReferenceModel = false
    @State private var photo: PhotosPickerItem?
    @State private var showResult: MobileJob?
    @FocusState private var editing: Bool
    private var lastResult: MobileJob? { store.completedJobs.first { store.localURL($0) != nil } }
    private var extending: Bool { store.draft.sourceJobID != nil }
    private var referenceUnsupported: Bool { store.model?.supportsInputImage == false }
    private var fps: Int { store.model?.fps ?? GenerationPresets.frameRate(store.draft.modelID) }
    var body: some View {
        let referenceTitle = store.reference == nil ? "Reference" : "Reference added"
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if extending {
                    StudioCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Label("Extend video", systemImage: "film.badge.plus")
                                Text("LTX 2.5 adds a new ending to your finished clip.").font(.caption).foregroundStyle(StudioTheme.muted)
                            }
                            Spacer()
                            Button("Clear") { if let model = store.model { store.draft.apply(model) } }
                        }
                    }
                } else {
                    Picker("Output type", selection: $store.draft.kind) {
                        Text("Image").tag("image"); Text("Video").tag("video")
                    }.pickerStyle(.segmented).onChange(of: store.draft.kind) { _, kind in
                        if store.model == nil, let model = store.models.first(where: { $0.mediaKind.lowercased() == kind }) {
                            store.draft.apply(model)
                        }
                    }
                    canvas
                    HStack(spacing: 8) {
                        Button { choosingReferenceModel = false; showModels = true } label: {
                            HStack(spacing: 6) { Text(store.model?.name ?? "Choose model").lineLimit(1); Image(systemName: "chevron.down").font(.caption2) }
                                .font(StudioTheme.font(12, weight: .medium)).padding(.horizontal, 12).padding(.vertical, 10)
                                .background(StudioTheme.raised, in: Capsule())
                        }.accessibilityIdentifier("choose-model")
                        Spacer(minLength: 4)
                        Button { showSettings = true } label: { Pill(text: "\(store.draft.width) × \(store.draft.height)", symbol: "crop") }
                            .accessibilityLabel("Canvas settings, \(store.draft.width) by \(store.draft.height)")
                    }
                }
                StudioCard {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionCaption(title: extending ? "Describe what happens next" : "Describe your next idea")
                        ZStack(alignment: .topLeading) {
                            if store.draft.prompt.isEmpty {
                                Text("A quiet landscape, a character, a world only you can imagine…")
                                    .font(StudioTheme.font(15)).foregroundStyle(StudioTheme.muted).padding(.top, 8).padding(.leading, 4).allowsHitTesting(false)
                            }
                            TextEditor(text: $store.draft.prompt).scrollContentBackground(.hidden)
                                .background(StudioTheme.surface)
                                .font(StudioTheme.font(15)).frame(minHeight: 96).focused($editing)
                                .accessibilityLabel("Prompt").accessibilityIdentifier("prompt-editor")
                        }
                        HStack(spacing: 8) {
                            if !extending {
                                Menu {
                                    Button("Choose from Photos", systemImage: "photo.on.rectangle") { showPhotos = true }
                                    Button("Choose from Files", systemImage: "folder") { showFiles = true }
                                } label: {
                                    Label(referenceTitle, systemImage: "photo.badge.plus")
                                        .font(StudioTheme.font(11, weight: .medium))
                                        .padding(.horizontal, 12).frame(minHeight: 44)
                                        .background(StudioTheme.raised, in: Capsule())
                                        .contentShape(Capsule())
                                }.disabled(referenceUnsupported)
                                    .accessibilityIdentifier("reference-button")
                            }
                            Button { showSettings = true } label: {
                                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44).background(StudioTheme.raised, in: Capsule())
                            }.accessibilityLabel("Generation settings").accessibilityIdentifier("settings-button")
                            Spacer(minLength: 0)
                            if extending {
                                Button("+\(store.draft.extendSeconds ?? 10) s") { showSettings = true }
                                    .accessibilityLabel("Extension duration")
                            } else if store.draft.kind == "video" {
                                Button(GenerationPresets.durationLabel(store.draft.frames, modelID: store.draft.modelID, fps: fps)) { showSettings = true }
                                    .accessibilityLabel("Video duration")
                            } else {
                                Text("\(store.draft.steps) steps").font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                            }
                        }
                        if !extending, let reference = store.reference, let image = UIImage(data: reference) {
                            HStack(spacing: 12) {
                                Image(uiImage: image).resizable().scaledToFill().frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 10)).allowsHitTesting(false)
                                Text("Reference image").font(StudioTheme.font(12))
                                Spacer()
                                Button { store.reference = nil; photo = nil } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }.accessibilityLabel("Remove reference")
                            }
                        }
                        if !extending, let model = store.model, referenceUnsupported {
                            Text("\(model.name) doesn’t support reference images.")
                                .font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                            if store.reference != nil {
                                Text("Choose a compatible model or remove the reference before generating.")
                                    .font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                                Button("Choose a compatible model") {
                                    choosingReferenceModel = true; showModels = true
                                }.font(StudioTheme.font(12, weight: .medium)).frame(minHeight: 44)
                            }
                        } else if !extending && store.reference != nil && store.model == nil {
                            Text("Connect to your Mac to use this reference.")
                                .font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                        }
                    }
                }
                if let notice = store.notice { Text(notice).font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted) }
            }.padding(.horizontal, 20).padding(.bottom, 16).frame(maxWidth: 740).frame(maxWidth: .infinity)
        }
        .background(StudioTheme.background)
        .scrollIndicators(.visible).scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !editing {
                VStack(spacing: 7) {
                    if store.connected {
                        Button { editing = false; Task { await store.generate() } } label: {
                            Label(extending ? "Extend on Mac" : "Generate on Mac", systemImage: "sparkles")
                        }.buttonStyle(StudioAction(primary: true)).disabled(!store.canGenerate || store.draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("generate-button")
                    } else {
                        Button { showConnection = true } label: { Label("Connect your Mac", systemImage: "desktopcomputer") }.buttonStyle(StudioAction(primary: true))
                    }
                    if !typeSize.isAccessibilitySize { Text("Your models. Your Mac. Your imagination.").font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted) }
                }.dynamicTypeSize(...DynamicTypeSize.accessibility1).padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10).frame(maxWidth: 740).frame(maxWidth: .infinity).background(StudioTheme.background)
            } else {
                HStack {
                    Text("Your idea").font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                    Spacer()
                    Button("Done") { editing = false }
                        .font(StudioTheme.font(12, weight: .medium))
                        .frame(minWidth: 60, minHeight: 44)
                        .accessibilityIdentifier("dismiss-keyboard")
                }.padding(.horizontal, 20).background(StudioTheme.background)
            }
        }
        .sheet(isPresented: $showModels) { ModelPicker(requiresReference: choosingReferenceModel) }
        .sheet(isPresented: $showSettings) { GenerationSettings() }
        .sheet(item: $showResult) { ResultView(record: $0) }
        .photosPicker(isPresented: $showPhotos, selection: $photo, matching: .images)
        .task(id: photo) {
            guard let item = photo else { return }
            defer { if !Task.isCancelled && photo == item { photo = nil } }
            do {
                if let data = try await item.loadTransferable(type: Data.self), !Task.isCancelled {
                    try store.setReference(data)
                }
            } catch { if !Task.isCancelled { store.error = error.localizedDescription } }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get(); let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 20 * 1024 * 1024 else { throw WorkspaceError.message("Choose a reference under 20 MB.") }
                try store.setReference(Data(contentsOf: url))
                photo = nil
            } catch { store.error = error.localizedDescription }
        }
    }
    private var canvas: some View {
        ZStack(alignment: .topLeading) {
            if let record = lastResult, let url = store.localURL(record) {
                Button { showResult = record } label: {
                    MediaThumbnail(url: url, video: record.isVideo).aspectRatio(1.45, contentMode: .fit).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Open last downloaded result")
                Text("Last saved result").font(StudioTheme.font(10, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 7)
                    .background(.black.opacity(0.7), in: Capsule()).padding(12).allowsHitTesting(false)
                if record.isVideo { Image(systemName: "play.circle.fill").font(.system(size: 38)).shadow(radius: 4).frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false) }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "sparkles.rectangle.stack").font(.system(size: 38, weight: .ultraLight)).foregroundStyle(StudioTheme.yellow)
                    Text("A little idea.\nEndless possibilities.").font(StudioTheme.font(22, weight: .semibold)).multilineTextAlignment(.center)
                    Text("Create on your Mac, from wherever you are.").font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted).multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth: .infinity).frame(minHeight: 220)
            }
        }.background(StudioTheme.surface).clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(StudioTheme.line).allowsHitTesting(false) }
    }
}

struct ModelPicker: View {
    let requiresReference: Bool
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    private var choices: [ReachRemoteModel] {
        store.models.filter { $0.mediaKind.lowercased() == store.draft.kind && (!requiresReference || $0.supportsInputImage) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Text("Tap a model to use it. Tap it again or swipe down to close.").font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted).frame(maxWidth: .infinity, alignment: .leading)
                    if store.models.isEmpty { EmptyWorkspace(symbol: "externaldrive", title: "Your Mac has the models", detail: "Connect and approve access to load the model catalog.") }
                    if requiresReference && !store.models.isEmpty && choices.isEmpty {
                        EmptyWorkspace(symbol: "photo", title: "No compatible model", detail: "Try the other output type or remove the reference.")
                    }
                    ForEach(choices) { model in
                        Button {
                            if store.draft.modelID == model.id { dismiss() }
                            else {
                                store.draft.apply(model)
                                if requiresReference { dismiss() }
                            }
                        } label: {
                            StudioCard {
                                HStack(spacing: 14) {
                                    Image(systemName: model.mediaKind.lowercased() == "video" ? "video" : "photo").foregroundStyle(StudioTheme.yellow).frame(width: 26)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(model.name).font(StudioTheme.font(14, weight: .medium)).multilineTextAlignment(.leading)
                                        Text("\(model.defaultWidth) × \(model.defaultHeight) · \(model.defaultSteps) steps\(model.supportsInputImage ? " · Reference supported" : "")").font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted)
                                    }
                                    Spacer(minLength: 0)
                                    if store.draft.modelID == model.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(StudioTheme.yellow) }
                                }
                            }
                        }.buttonStyle(.plain).accessibilityIdentifier("model-\(model.id)")
                    }
                }.padding(20)
            }.refreshable { await store.refresh(includeCatalog: true) }
                .background(StudioTheme.background).navigationTitle("Choose a model").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark)
    }
}

struct GenerationSettings: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    private var fps: Int { store.model?.fps ?? GenerationPresets.frameRate(store.draft.modelID) }
    private var extending: Bool { store.draft.sourceJobID != nil }
    private var referenceUnsupported: Bool { store.model?.supportsInputImage == false }
    private var recipe: String { store.model?.recipeID ?? store.draft.modelID }
    private var isLTX25: Bool { recipe == GenerationPresets.ltx25 }
    private var canvasPresets: [String] {
        GenerationPresets.canvases(recipe, video: store.draft.kind == "video",
                                   width: store.model?.defaultWidth ?? 768, height: store.model?.defaultHeight ?? 768)
    }
    private var durationChoices: [Int] {
        Array(Set(GenerationPresets.durationPresets(store.draft.modelID,
            defaultFrames: store.model?.defaultFrames ?? 49, fps: fps) + [store.draft.frames])).sorted()
    }
    private var stepChoices: [Int] {
        Array(Set(GenerationPresets.steps(recipe, default: store.model?.defaultSteps ?? 4) + [store.draft.steps])).sorted()
    }
    private var guidanceChoices: [Double] {
        Array(Set(GenerationPresets.guidance(recipe, default: store.model?.defaultGuidance ?? 1) + [store.draft.guidance])).sorted()
    }
    var body: some View {
        NavigationStack {
            Form {
                if !extending {
                    Section("Canvas") {
                        if isLTX25 {
                            LabeledContent("Size", value: "\(store.draft.width) × \(store.draft.height)")
                        } else {
                        HStack { Text("Width"); Spacer(); TextField("Width", value: $store.draft.width, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing).accessibilityIdentifier("canvas-width") }
                        HStack { Text("Height"); Spacer(); TextField("Height", value: $store.draft.height, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        }
                        Menu("Canvas presets") {
                            ForEach(canvasPresets, id: \.self) { size in
                                Button(size) {
                                    let dimensions = size.components(separatedBy: " × ").compactMap(Int.init)
                                    guard dimensions.count == 2 else { return }
                                    store.draft.width = dimensions[0]; store.draft.height = dimensions[1]
                                }
                            }
                        }
                        if !isLTX25 {
                            Text(store.draft.modelID == "h3" ? "Use multiples of 32." : "Use multiples of 64.").font(.caption).foregroundStyle(.secondary)
                        }
                    }.listRowBackground(StudioTheme.surface).listRowSeparatorTint(StudioTheme.line)
                }
                Section("Generation") {
                    if extending {
                        Picker("Add time", selection: Binding(get: { store.draft.extendSeconds ?? 10 }, set: { store.draft.extendSeconds = $0 })) {
                            ForEach(GenerationPresets.extensionSeconds, id: \.self) { Text("+\($0) s").tag($0) }
                        }
                        if let rate = store.draft.sourceFPS {
                            Text("About \(GenerationPresets.extensionFrames(seconds: store.draft.extendSeconds ?? 10, fps: rate)) added frames · \(rate) fps")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("The frame count follows the source video.").font(.caption).foregroundStyle(.secondary)
                        }
                    } else if store.draft.kind == "video" {
                        Picker("Duration", selection: $store.draft.frames) {
                            ForEach(durationChoices, id: \.self) { count in
                                Text(GenerationPresets.durationLabel(count, modelID: store.draft.modelID, fps: fps)).tag(count)
                            }
                        }
                        if !isLTX25 && recipe != "h3" {
                            Picker("More durations", selection: $store.draft.frames) {
                                ForEach(GenerationPresets.validFrames(store.draft.modelID), id: \.self) { count in
                                    Text(GenerationPresets.durationLabel(count, modelID: store.draft.modelID, fps: fps)).tag(count)
                                }
                            }.pickerStyle(.navigationLink)
                        }
                        Text("\(store.draft.frames) frames · \(fps) fps").font(.caption).foregroundStyle(.secondary)
                    }
                    if !extending && recipe == "h3" {
                        Picker("Quality", selection: $store.draft.steps) {
                            Text("Fast · 4 steps").tag(4)
                            Text("Base · 49 steps").tag(49)
                        }
                    } else if !extending && !isLTX25 {
                        Picker("Steps", selection: $store.draft.steps) {
                            ForEach(stepChoices, id: \.self) { count in
                                Text(count == store.model?.defaultSteps ? "\(count) · recommended" : "\(count)").tag(count)
                            }
                        }
                        Picker("Guidance", selection: $store.draft.guidance) {
                            ForEach(guidanceChoices, id: \.self) { value in Text(value.formatted()).tag(value) }
                        }.disabled(guidanceChoices.count == 1)
                    }
                    if !extending && !isLTX25 && recipe != "h3" {
                        DisclosureGroup("Custom sampling") {
                            TextField("Steps", value: $store.draft.steps, format: .number.grouping(.never))
                                .keyboardType(.numberPad).accessibilityLabel("Custom steps")
                            if guidanceChoices.count > 1 {
                                TextField("Guidance", value: $store.draft.guidance, format: .number)
                                    .keyboardType(.decimalPad).accessibilityLabel("Custom guidance")
                            }
                        }
                    }
                    HStack {
                        TextField("Seed · random when empty", text: $store.draft.seed).keyboardType(.numberPad)
                            .accessibilityLabel("Seed, leave empty for random")
                        Button { store.draft.seed = String(UInt32.random(in: .min ... .max)) } label: {
                            Image(systemName: "dice").accessibilityLabel("Randomize seed")
                        }.buttonStyle(.plain)
                    }
                }.listRowBackground(StudioTheme.surface).listRowSeparatorTint(StudioTheme.line)
                if !extending && GenerationPresets.supportsNegativePrompt(recipe) {
                    Section("Leave out") { TextField("Negative prompt (optional)", text: $store.draft.negativePrompt, axis: .vertical).lineLimit(3...6) }.listRowBackground(StudioTheme.surface)
                }
                if !extending, let model = store.model { Section { Button("Restore model defaults") { store.draft.apply(model) } }.listRowBackground(StudioTheme.surface) }
            }.scrollContentBackground(.hidden).background(StudioTheme.background)
                .font(StudioTheme.font(14)).foregroundStyle(StudioTheme.ink).tint(StudioTheme.yellow)
                .toolbarBackground(StudioTheme.background, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
                .navigationTitle("Shape the result").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("settings-done") } }
        }.preferredColorScheme(.dark)
    }
}
