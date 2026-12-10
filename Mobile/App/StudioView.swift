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
    @State private var photo: PhotosPickerItem?
    @State private var showResult: MobileJob?
    @FocusState private var editing: Bool
    private var lastResult: MobileJob? { store.completedJobs.first { store.localURL($0) != nil } }
    var body: some View {
        let referenceTitle = store.reference == nil ? "Reference" : "Reference added"
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Output type", selection: $store.draft.kind) {
                    Text("Image").tag("image"); Text("Video").tag("video")
                }.pickerStyle(.segmented).onChange(of: store.draft.kind) { _, kind in
                    if let model = store.models.first(where: { $0.mediaKind.lowercased() == kind }) { store.draft.apply(model) }
                }
                canvas
                HStack(spacing: 8) {
                    Button { showModels = true } label: {
                        HStack(spacing: 6) { Text(store.model?.name ?? "Choose model").lineLimit(1); Image(systemName: "chevron.down").font(.caption2) }
                            .font(StudioTheme.font(12, weight: .medium)).padding(.horizontal, 12).padding(.vertical, 10)
                            .background(StudioTheme.raised, in: Capsule())
                    }.accessibilityIdentifier("choose-model")
                    Spacer(minLength: 4)
                    Button { showSettings = true } label: { Pill(text: "\(store.draft.width) × \(store.draft.height)", symbol: "crop") }
                        .accessibilityLabel("Canvas settings, \(store.draft.width) by \(store.draft.height)")
                }
                StudioCard {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionCaption(title: "Describe your next idea")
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
                            PhotosPicker(selection: $photo, matching: .images) {
                                Label(referenceTitle, systemImage: "photo.badge.plus")
                                    .font(StudioTheme.font(11, weight: .medium))
                                    .padding(10).background(StudioTheme.raised, in: Capsule())
                            }.disabled(store.model?.supportsInputImage != true)
                            Button { showSettings = true } label: {
                                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44).background(StudioTheme.raised, in: Capsule())
                            }.accessibilityLabel("Generation settings").accessibilityIdentifier("settings-button")
                            Spacer(minLength: 0)
                            Text("\(store.draft.steps) steps").font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                        }
                        if let reference = store.reference, let image = UIImage(data: reference) {
                            HStack(spacing: 12) {
                                Image(uiImage: image).resizable().scaledToFill().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 10))
                                Text("Reference image").font(StudioTheme.font(12))
                                Spacer()
                                Button { store.reference = nil; photo = nil } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }.accessibilityLabel("Remove reference")
                            }
                        }
                        if store.model?.supportsInputImage == true {
                            Button("Choose reference from Files") { showFiles = true }.font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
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
                            Label("Generate on Mac", systemImage: "sparkles")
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
        .sheet(isPresented: $showModels) { ModelPicker() }
        .sheet(isPresented: $showSettings) { GenerationSettings() }
        .sheet(item: $showResult) { ResultView(record: $0) }
        .onChange(of: photo) { _, item in
            Task {
                do { if let data = try await item?.loadTransferable(type: Data.self) { try store.setReference(data) } }
                catch { store.error = error.localizedDescription }
            }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get(); let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 20 * 1024 * 1024 else { throw WorkspaceError.message("Choose a reference under 20 MB.") }
                try store.setReference(Data(contentsOf: url))
            } catch { store.error = error.localizedDescription }
        }
    }
    private var canvas: some View {
        ZStack(alignment: .topLeading) {
            if let record = lastResult, let url = store.localURL(record) {
                Button { showResult = record } label: {
                    MediaThumbnail(url: url, video: record.isVideo).frame(maxWidth: .infinity).aspectRatio(1.45, contentMode: .fit).clipped()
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
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(StudioTheme.line))
    }
}

struct ModelPicker: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Text("Tap a model to use it. Tap it again or swipe down to close.").font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted).frame(maxWidth: .infinity, alignment: .leading)
                    if store.models.isEmpty { EmptyWorkspace(symbol: "externaldrive", title: "Your Mac has the models", detail: "Connect and approve access to load the model catalog.") }
                    ForEach(store.models.filter { $0.mediaKind.lowercased() == store.draft.kind }) { model in
                        Button {
                            if store.draft.modelID == model.id { dismiss() }
                            else {
                                store.draft.apply(model)
                                if !model.supportsInputImage { store.reference = nil }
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
            }.background(StudioTheme.background).navigationTitle("Choose a model").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark)
    }
}

struct GenerationSettings: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Canvas") {
                    HStack { Text("Width"); Spacer(); TextField("Width", value: $store.draft.width, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing).accessibilityIdentifier("canvas-width") }
                    HStack { Text("Height"); Spacer(); TextField("Height", value: $store.draft.height, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    HStack {
                        ForEach(["Square", "Portrait", "Landscape"], id: \.self) { shape in
                            Button(shape) {
                                store.draft.width = shape == "Portrait" ? 512 : 768
                                store.draft.height = shape == "Landscape" ? 512 : 768
                            }.font(StudioTheme.font(11, weight: .medium)).buttonStyle(.plain)
                                .foregroundStyle(StudioTheme.yellow).padding(.vertical, 9).frame(maxWidth: .infinity)
                                .background(StudioTheme.raised, in: Capsule())
                        }
                    }
                    Text("Dimensions use multiples of 64. Your Mac validates model-specific limits.").font(.caption).foregroundStyle(.secondary)
                }.listRowBackground(StudioTheme.surface).listRowSeparatorTint(StudioTheme.line)
                Section("Generation") {
                    Stepper("Steps: \(store.draft.steps)", value: $store.draft.steps, in: 1...150)
                    HStack { Text("Guidance"); Spacer(); TextField("Guidance", value: $store.draft.guidance, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    TextField("Seed · random when empty", text: $store.draft.seed).keyboardType(.numberPad).accessibilityLabel("Seed, leave empty for random")
                    if store.draft.kind == "video" {
                        HStack { Text("Frames"); Spacer(); TextField("Frames", value: $store.draft.frames, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                        Text("LTX: 8n + 1 · Wan: 4n + 1 · H3: 22, 56 or 124.").font(.caption).foregroundStyle(.secondary)
                    }
                }.listRowBackground(StudioTheme.surface).listRowSeparatorTint(StudioTheme.line)
                Section("Leave out") { TextField("Negative prompt (optional)", text: $store.draft.negativePrompt, axis: .vertical).lineLimit(3...6) }.listRowBackground(StudioTheme.surface)
                if let model = store.model { Section { Button("Restore model defaults") { store.draft.apply(model) } }.listRowBackground(StudioTheme.surface) }
            }.scrollContentBackground(.hidden).background(StudioTheme.background)
                .font(StudioTheme.font(14)).foregroundStyle(StudioTheme.ink).tint(StudioTheme.yellow)
                .toolbarBackground(StudioTheme.background, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
                .navigationTitle("Shape the result").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("settings-done") } }
        }.preferredColorScheme(.dark)
    }
}
