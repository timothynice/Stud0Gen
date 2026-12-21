import SwiftUI
import AVKit
import H3Core

let accent = Studi0Theme.brand
let primarySlate = Studi0Theme.primary
let panelColor = Studi0Theme.card

@main struct Stud0GenApp: App {
    @StateObject private var studio = Studio()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    init() { Studi0Theme.registerFonts() }
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(studio).preferredColorScheme(.dark)
                .frame(minWidth: 1100, minHeight: 740)
                .onAppear { delegate.studio = studio }
        }.defaultSize(width: 1320, height: 860)
            .windowStyle(.hiddenTitleBar)
            .commands {
                CommandGroup(replacing: .newItem) {
                    Button("New generation") { studio.selected = nil }.keyboardShortcut("n")
                    Button("Import media…") { studio.importVideos() }.keyboardShortcut("o")
                }
                CommandGroup(after: .appInfo) { Button("Credits & licenses") { studio.credits = true } }
                CommandGroup(replacing: .appSettings) { Button("Model setup…") { studio.setup = true }.keyboardShortcut(",") }
            }
    }
}
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var studio: Studio?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let studio, studio.busy || studio.downloading || studio.checking else { return .terminateNow }
        let alert = NSAlert(); alert.messageText = "Stop the current task and quit?"; alert.informativeText = "A generation will be marked interrupted. Partial model downloads can be resumed next time."
        alert.addButton(withTitle: "Keep working"); alert.addButton(withTitle: "Stop and quit")
        if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
        studio.cancel(); studio.stopDownload(); return .terminateNow
    }
}
struct ContentView: View {
    @EnvironmentObject var studio: Studio
    @AppStorage("libraryVisible") private var libraryVisible = true
    @AppStorage("runtimeVisible") private var runtimeVisible = false
    @State private var creativePanel: CreativePanel?
    private enum CreativePanel: String, Identifiable { case explore, looks, kits; var id: String { rawValue } }
    @State var deleteCandidate: Generation?
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: "sparkles.rectangle.stack").font(.title2).foregroundStyle(accent)
                Text("Stud0Gen").font(Studi0Theme.font(size: 21, weight: .semibold))
                Text("STUDI0 / GENERATIVE WORKSPACE").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(.secondary).padding(.leading, 8)
                Spacer()
                Menu {
                    Button("Explore & compare") { creativePanel = .explore }
                    Button("Project Looks") { creativePanel = .looks }
                    Button("Asset Kits") { creativePanel = .kits }
                } label: { Label("Create", systemImage: "square.stack.3d.up") }
                Menu {
                    Button("Model setup…", systemImage: "externaldrive") { studio.setup = true }
                    Divider()
                    Button("Info & credits…", systemImage: "info.circle") { studio.credits = true }
                } label: { Image(systemName: "gearshape") }
                .menuIndicator(.hidden).accessibilityLabel("Settings").help("Settings")
                .accessibilityIdentifier("settingsMenu")
            }.buttonStyle(Studi0ButtonStyle()).padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 19)
            Divider()
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ScrollView { composer.padding(24).background(OverlayScrollTreatment()) }
                    Divider()
                    generationControls.padding(20)
                }.frame(width: 330).background(panelColor.opacity(0.5))
                Divider()
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(studio.current == nil ? "A little imagination. All local." : "Your creative workspace.").font(Studi0Theme.font(size: 24, weight: .medium))
                            Text(studio.current?.state ?? "Describe a scene and make it move.").font(Studi0Theme.font(size: 12)).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    preview.frame(maxWidth: .infinity, maxHeight: .infinity)
                    if let job = studio.current {
                        HStack(spacing: 8) {
                            if job.extendSeconds == nil { tag("\(job.width) × \(job.height)") }
                            if let seconds = job.extendSeconds { tag("+\(seconds) s extension") }
                            else if job.mediaKind == .video && job.mode != "Imported" {
                                tag(GenerationPresets.durationLabel(job.frames, modelID: job.modelID, fps: job.fps))
                                tag("\(job.frames) frames")
                            }
                            if job.mode != "Imported" { tag(job.model.name) }
                            if job.mode != "Imported" { tag("Seed \(job.seed)") }
                            Spacer()
                            Text(time(job.elapsed)).monospacedDigit().foregroundStyle(.secondary).font(.caption)
                        }
                        Text(job.prompt).font(Studi0Theme.font(size: 13)).lineLimit(3).textSelection(.enabled)
                        HStack {
                            if studio.canExtend(job) {
                                Button("Extend video", systemImage: "film.badge.plus") { studio.extend(job) }
                            }
                            Button("Reuse settings", systemImage: "arrow.uturn.backward") { studio.reuse(job) }.disabled(job.mode == "Imported")
                            Button("Show in Finder", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: job.output)]) }
                            Spacer()
                            Button(job.mediaKind == .image ? "Export image…" : "Export video…", systemImage: "square.and.arrow.up") { studio.export(job) }.disabled(!["Completed", "Imported", "Preview failed"].contains(job.state))
                        }.font(Studi0Theme.font(size: 11))
                    }

                }.padding(26).frame(maxWidth: .infinity)
                Divider()
                if libraryVisible {
                    library.frame(width: 320).background(Studi0Theme.sidebar)
                } else {
                    libraryToggle
                        .frame(width: 44)
                        .background(Studi0Theme.sidebar)
                }
            }
            runtimeDrawer
            Divider()
            HStack(spacing: 10) {
                Text(studio.current?.state ?? "Ready").foregroundStyle(.secondary)
                Spacer()
                Circle().fill(accent).frame(width: 6, height: 6).accessibilityHidden(true)
                Text(studio.busy ? "Generating locally" : "Local workspace")
            }.font(Studi0Theme.font(size: 10)).padding(.horizontal, 18).padding(.vertical, 8)
        }.background(Studi0Theme.background).font(Studi0Theme.font(size: 12)).tint(accent).buttonStyle(Studi0ButtonStyle())
            .sheet(item: $creativePanel) { panel in
                switch panel {
                case .explore: ExplorePanel(studio: studio)
                case .looks: ProjectLooksPanel(studio: studio)
                case .kits: AssetKitsPanel(studio: studio)
                }
            }
            .sheet(isPresented: $studio.setup) { SetupView().environmentObject(studio) }
            .sheet(isPresented: $studio.credits) { CreditsView().environmentObject(studio) }
            .alert("Needs attention", isPresented: Binding(get: { studio.error != nil }, set: { if !$0 { studio.error = nil } })) { Button("OK") { studio.error = nil } } message: { Text(studio.error ?? "") }
            .confirmationDialog("Move this generation to Trash?", isPresented: Binding(get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } })) {
                Button("Move to Trash", role: .destructive) { if let job = deleteCandidate { studio.remove(job) }; deleteCandidate = nil }
            }
    }
    var runtimeDrawer: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                Button { withAnimation(.easeInOut(duration: 0.18)) { runtimeVisible.toggle() } } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "terminal")
                        Text("Runtime")
                        Image(systemName: runtimeVisible ? "chevron.down" : "chevron.up").font(.system(size: 9, weight: .semibold))
                        Spacer(minLength: 0)
                    }.padding(.vertical, 8).padding(.leading, 18)
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                }.keyboardShortcut("r", modifiers: [.command, .shift])
                    .accessibilityIdentifier("toggleRuntime")
                    .accessibilityValue(runtimeVisible ? "Expanded" : "Collapsed")
            }.font(Studi0Theme.font(size: 11))
            if runtimeVisible {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 24) {
                        HStack(spacing: 8) {
                            Button {
                                if let job = studio.current {
                                    NSWorkspace.shared.open(URL(fileURLWithPath: job.output).deletingLastPathComponent().appendingPathComponent("runtime.log"))
                                }
                            } label: {
                                Image(systemName: "square.and.arrow.down").font(.system(size: 11))
                            }
                            .disabled(!savedLogAvailable)
                            .help("Open saved runtime log")
                            .accessibilityLabel("Open saved runtime log")
                            .accessibilityIdentifier("openSavedRuntimeLog")
                            Label(studio.engineAvailable ? "Engine ready" : "Engine setup needed", systemImage: "cpu")
                        }
                        Text(studio.active?.model.name ?? studio.model.name).lineLimit(1)
                        Spacer()
                        Text(time(studio.active?.elapsed ?? studio.current?.elapsed ?? 0)).monospacedDigit()
                    }.foregroundStyle(.secondary)
                    Text(studio.active?.detail ?? "No generation running").lineLimit(2)
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(runtimeText).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Color.clear.frame(height: 1).id("runtimeLogEnd")
                            }.padding(10).background(OverlayScrollTreatment())
                        }.onAppear { proxy.scrollTo("runtimeLogEnd", anchor: .bottom) }
                            .onChange(of: studio.logs) { _, _ in
                                if studio.current?.id == studio.activeID { proxy.scrollTo("runtimeLogEnd", anchor: .bottom) }
                            }
                    }.background(.black.opacity(0.18)).clipShape(RoundedRectangle(cornerRadius: 6))
                }.font(Studi0Theme.font(size: 11)).padding(.horizontal, 18).padding(.bottom, 14).frame(height: 160)
            }
        }.background(Studi0Theme.sidebar)
    }
    private var savedLogAvailable: Bool {
        guard let job = studio.current, !job.output.isEmpty else { return false }
        return FileManager.default.fileExists(atPath: URL(fileURLWithPath: job.output).deletingLastPathComponent().appendingPathComponent("runtime.log").path)
    }
    private var runtimeText: String {
        if let job = studio.current, job.id != studio.activeID, savedLogAvailable,
           let text = try? String(contentsOf: URL(fileURLWithPath: job.output).deletingLastPathComponent().appendingPathComponent("runtime.log"), encoding: .utf8) {
            return String(text.suffix(80_000))
        }
        if studio.current?.id == studio.activeID || studio.current == nil { return studio.logs.isEmpty ? "No runtime messages yet." : studio.logs }
        return "No saved runtime log for this generation."
    }
    var libraryToggle: some View {
        Button { libraryVisible.toggle() } label: {
            VStack(spacing: 0) {
                Image(systemName: libraryVisible ? "chevron.right" : "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 24, height: 24)
                if !libraryVisible {
                    Text("Library").font(Studi0Theme.font(size: 10, weight: .medium))
                        .fixedSize().rotationEffect(.degrees(-90)).frame(width: 24, height: 70)
                    Spacer(minLength: 0)
                }
            }
            .padding(.top, libraryVisible ? 0 : 12)
            .frame(maxWidth: .infinity, maxHeight: libraryVisible ? nil : .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(Studi0ButtonStyle())
        .help(libraryVisible ? "Collapse library (⌘⇧L)" : "Expand library (⌘⇧L)")
        .keyboardShortcut("l", modifiers: [.command, .shift])
        .accessibilityLabel(libraryVisible ? "Collapse library" : "Expand library")
        .accessibilityIdentifier("toggleLibrary")
        .accessibilityValue(libraryVisible ? "Expanded" : "Collapsed")
    }
    var library: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("LIBRARY").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(studio.items.count)").font(.caption).foregroundStyle(.secondary)
                    libraryToggle.fixedSize()
                }
                HStack {
                    Button("New", systemImage: "plus") { studio.selected = nil }
                        .accessibilityIdentifier("newGeneration").help("New generation (⌘N)")
                    Spacer()
                    Button("Import", systemImage: "square.and.arrow.down") { studio.importVideos() }
                        .accessibilityIdentifier("importMedia").help("Import images or videos (⌘O)")
                }.padding(.vertical, 4)
                Studi0Field(placeholder: "Search generations", text: $studio.search).font(Studi0Theme.font(size: 11))
            }.padding(.horizontal, 16)
            ScrollView(.vertical) {
                LazyVStack(spacing: 10) {
                    ForEach(studio.filtered) { job in
                        Button { studio.selected = job.id } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                if let image = NSImage(contentsOfFile: job.thumbnail) {
                                    Image(nsImage: image).resizable().scaledToFit()
                                        .frame(maxWidth: .infinity)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                } else {
                                    ZStack { Color.white.opacity(0.04); Image(systemName: job.state == "Failed" ? "exclamationmark.triangle" : "film.stack").foregroundStyle(.secondary) }.frame(height: 72).clipShape(RoundedRectangle(cornerRadius: 6))
                                }
                                Text(job.prompt).font(Studi0Theme.font(size: 11, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                                HStack { Text(job.state).foregroundStyle(job.state == "Completed" ? accent : .secondary); Spacer(); Text(job.created, style: .date).foregroundStyle(.secondary) }.font(Studi0Theme.font(size: 9))
                            }.padding(9).background(studio.selected == job.id ? accent.opacity(0.1) : Color.white.opacity(0.02)).clipShape(RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(studio.selected == job.id ? accent.opacity(0.5) : .clear))
                        }.buttonStyle(Studi0ButtonStyle()).contextMenu {
                            if studio.canExtend(job) { Button("Extend video") { studio.extend(job) } }
                            Button("Reuse settings") { studio.reuse(job) }.disabled(job.mode == "Imported")
                            Button("Move to Trash", role: .destructive) { deleteCandidate = job }.disabled(job.id == studio.activeID)
                        }
                    }
                    if studio.items.isEmpty { Text("Your ideas will live here.\nEvery prompt and seed, saved.").font(Studi0Theme.font(size: 12)).foregroundStyle(.secondary).padding(.top, 30) }
                }
                .frame(maxWidth: .infinity)
                // Reserve a stable gutter and center the overlay scroller in it.
                // Button styling adds another 6 points to the card's right inset.
                .padding(.leading, 16).padding(.trailing, 32).padding(.vertical, 2)
                .background(OverlayScrollTreatment(trailingScrollerInset: 12))
            }
        }.padding(.vertical, 16)
    }
    var composer: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 5) {
                Text(studio.inputVideo == nil ? "Make something new." : "Extend your video.").font(Studi0Theme.font(size: 22, weight: .medium))
                Text(studio.inputVideo != nil ? "Describe what happens next." : studio.model.mediaKind == .image ? "Text → image" : "Text + imagination → video").font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 10) {
                label("01", "Choose your model")
                ModelDropdown()
                Text(studio.model.strengths).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Image(systemName: studio.model.mediaKind == .image ? "photo" : "film")
                    Text(studio.modelStatus(studio.model)).lineLimit(3)
                }.font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 9) {
                label("02", "Describe your idea")
                OverlayTextEditor(text: $studio.prompt).padding(9).frame(height: 135).background(Color.white.opacity(0.035)).clipShape(RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.1))).accessibilityIdentifier("promptEditor")
                if studio.inputVideo == nil && studio.model.supportsNegativePrompt {
                    Text("Negative prompt").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                    Studi0Field(placeholder: "What to leave out (optional)", text: $studio.negativePrompt)
                }
                if studio.inputVideo == nil && studio.model.backend == .ltxDesktop { VideoInputsView(studio: studio) }
                if studio.inputVideo == nil && studio.model.supportsInputImage && studio.videoInputs.keyframes.isEmpty {
                    HStack {
                        Button { studio.chooseInputImage() } label: { Label(studio.model.inputImageLabel + "…", systemImage: "photo.badge.plus") }
                        if !studio.inputImage.isEmpty { Button { studio.inputImage = "" } label: { Image(systemName: "xmark.circle") }.help("Remove " + studio.model.inputImageLabel.lowercased()) }
                    }.buttonStyle(Studi0ButtonStyle()).font(Studi0Theme.font(size: 11))
                    Text(studio.model.imageInputGuidance).font(.caption).foregroundStyle(.secondary)
                    if !studio.inputImage.isEmpty {
                        HStack(spacing: 8) {
                            if let reference = NSImage(contentsOfFile: studio.inputImage) {
                                Image(nsImage: reference).resizable().scaledToFit().frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityHidden(true)
                                Text(studio.model.inputImageLabel + " attached")
                            } else {
                                Text(studio.model.inputImageLabel + " missing. Choose it again.")
                            }
                        }.font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                label("03", "Shape the result")
                if let source = studio.inputVideo {
                    HStack {
                        Label(URL(fileURLWithPath: source).lastPathComponent, systemImage: "film").lineLimit(1)
                        Spacer()
                        Button("Clear") { studio.inputVideo = nil }
                    }
                    Picker("Add time", selection: $studio.extendSeconds) {
                        ForEach(GenerationPresets.extensionSeconds, id: \.self) { Text("+\($0) s").tag($0) }
                    }
                    if let fps = studio.sourceFPS {
                        Text("About \(GenerationPresets.extensionFrames(seconds: studio.extendSeconds, fps: fps)) added frames · \(fps) fps")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("The frame count follows the source video.").font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    CanvasDropdown(selection: $studio.resolution, presets: studio.model.canvasPresets)
                    if studio.model.isVideo {
                        Picker("Duration", selection: $studio.frames) {
                            ForEach(Array(Set(studio.model.framePresets + [studio.frames])).sorted(), id: \.self) { count in
                                Text(GenerationPresets.durationLabel(count, modelID: studio.modelID, fps: studio.model.fps)).tag(count)
                            }
                        }
                        if studio.model.backend == .drawThings {
                            Menu("More durations") {
                                Picker("Duration", selection: $studio.frames) {
                                    ForEach(GenerationPresets.validFrames(studio.modelID), id: \.self) { count in
                                        Text(GenerationPresets.durationLabel(count, modelID: studio.modelID, fps: studio.model.fps)).tag(count)
                                    }
                                }
                            }
                        }
                        Text("\(studio.frames) frames").font(.caption).foregroundStyle(.secondary)
                        Text("\(studio.model.fps) fps · \(studio.modelID == "wan22-ti2v" || (studio.model.backend == .ltxDesktop && !studio.videoInputs.audio) ? "Silent video" : "Generated audio")").font(.caption).foregroundStyle(.secondary)
                    }
                    if studio.model.backend == .h3 {
                        Picker("Quality", selection: $studio.mode) {
                            Text("Fast · 4 steps").tag("Fast · 4 steps")
                            Text("Base · 49 steps").tag("Base · 49 steps")
                        }
                    } else if studio.model.backend != .ltxDesktop {
                        Picker("Steps", selection: $studio.steps) {
                            ForEach(studio.model.stepPresets, id: \.self) { Text("\($0)\($0 == studio.model.defaultSteps ? " · recommended" : "")").tag($0) }
                            if !studio.model.stepPresets.contains(studio.steps) { Text("\(studio.steps) · reused").tag(studio.steps) }
                        }
                        Picker("Guidance", selection: $studio.guidance) {
                            ForEach(studio.model.guidancePresets, id: \.self) { Text($0.formatted()).tag($0) }
                            if !studio.model.guidancePresets.contains(studio.guidance) { Text("\(studio.guidance.formatted()) · reused").tag(studio.guidance) }
                        }.disabled(studio.model.guidancePresets.count == 1)
                        if studio.model.guidancePresets.count == 1 { Text("Distilled recipe · guidance 1 recommended.").font(.caption).foregroundStyle(.secondary) }
                    }
                }
                HStack { Text("Seed"); Spacer(); Studi0Field(placeholder: "42", text: $studio.seed).multilineTextAlignment(.trailing).frame(width: 110); Button { studio.seed = "\(UInt32.random(in: 0...UInt32.max))" } label: { Image(systemName: "dice") }.help("Randomize seed") }
            }.font(Studi0Theme.font(size: 12))

        }
    }
    var generationControls: some View {
            VStack(alignment: .leading, spacing: 11) {
                Button { studio.start() } label: {
                    HStack { Image(systemName: "sparkles"); Text(studio.inputVideo != nil ? "Extend video" : studio.model.mediaKind == .image ? "Generate image" : "Generate video").fontWeight(.semibold); Spacer(); Image(systemName: "arrow.up.right") }.padding(.vertical, 10).padding(.horizontal, 8).foregroundStyle(accent)
                }.buttonStyle(Studi0ButtonStyle(prominent: true)).tint(primarySlate).disabled(studio.busy || studio.downloading || studio.checking).accessibilityIdentifier("generateButton")
                if studio.busy {
                    generationProgress
                    Text(studio.active?.detail ?? "Working…").font(Studi0Theme.font(size: 10))
                    Button("Cancel generation", role: .destructive) { studio.cancel() }.font(Studi0Theme.font(size: 11)).accessibilityIdentifier("cancelButton")
                }
            }
    }
    var generationProgress: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let progress = studio.samplingProgress {
                ProgressView(value: progress.fraction).progressViewStyle(.linear)
                    .accessibilityLabel("Sampling progress")
                    .accessibilityValue(progress.label)
            } else {
                ProgressView().controlSize(.small)
            }
            Text("Elapsed \(time(studio.active?.elapsed ?? 0).isEmpty ? "0m 0s" : time(studio.active?.elapsed ?? 0))")
                .font(Studi0Theme.font(size: 10)).monospacedDigit().foregroundStyle(.secondary)
        }
    }
    @ViewBuilder var preview: some View {
        if let job = studio.current, ["Completed", "Imported"].contains(job.state), FileManager.default.fileExists(atPath: job.preview) {
            if job.mediaKind == .image, let image = NSImage(contentsOfFile: job.preview) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity).clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                MovieView(url: URL(fileURLWithPath: job.preview)).id(job.preview).clipShape(RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.08)))
            }
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(red: 0.18, green: 0.22, blue: 0.28), panelColor, .black.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                VStack(spacing: 16) {
                    if studio.current?.id == studio.activeID && studio.busy { generationProgress.frame(maxWidth: 320) } else { Image(systemName: "play.rectangle.on.rectangle").font(Studi0Theme.font(size: 50, weight: .ultraLight)).foregroundStyle(accent.opacity(0.7)) }
                    Text(studio.current?.detail ?? "Your next idea goes here.").font(Studi0Theme.font(size: 16, weight: .medium)).multilineTextAlignment(.center)
                    Text(studio.current?.id == studio.activeID && studio.busy ? "Loading → Sampling → Decoding → Saving" : (studio.current == nil ? "Write a prompt. Pick a canvas. Press play." : "Prompts and creations stay on this Mac.")).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary)
                }.padding(32)
            }.overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.08)))
        }
    }
    func label(_ number: String, _ text: String) -> some View { HStack(spacing: 8) { Text(number).font(.system(size: 10, design: .monospaced)).foregroundStyle(accent); Text(text).font(Studi0Theme.font(size: 12, weight: .medium)) } }
    func tag(_ text: String) -> some View { Text(text).font(.system(size: 9, design: .monospaced)).padding(.horizontal, 7).padding(.vertical, 5).background(.white.opacity(0.05)).clipShape(Capsule()) }
    func time(_ value: Double) -> String { value > 0 ? "\(Int(value) / 60)m \(Int(value) % 60)s" : "" }
}
struct MovieView: NSViewRepresentable {
    let url: URL
    // Avoid the SwiftUI VideoPlayer overlay: its generic VideoPlayerView superclass
    // metadata aborts on the tested macOS 26 / Swift 6.4 SDK combination.
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView(); view.controlsStyle = .floating
        view.videoGravity = .resizeAspect; view.player = AVPlayer(url: url)
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if (view.player?.currentItem?.asset as? AVURLAsset)?.url != url { view.player?.replaceCurrentItem(with: AVPlayerItem(url: url)) }
    }
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause(); view.player?.replaceCurrentItem(with: nil)
    }
}
struct OverlayTextEditor: NSViewRepresentable {
    @Binding var text: String
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView(); scroll.drawsBackground = false
        scroll.hasVerticalScroller = true; scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = false
        let view = NSTextView(); view.isRichText = false; view.drawsBackground = false
        view.font = NSFont(name: "Poppins-Regular", size: 13) ?? NSFont.systemFont(ofSize: 13); view.textColor = .labelColor
        view.insertionPointColor = NSColor(calibratedRed: 1, green: 0.982, blue: 0.46, alpha: 1)
        view.selectedTextAttributes = [.backgroundColor: NSColor(calibratedRed: 1, green: 0.982, blue: 0.46, alpha: 0.3), .foregroundColor: NSColor.labelColor]
        view.isVerticallyResizable = true; view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]; view.textContainer?.widthTracksTextView = true
        view.textContainerInset = NSSize(width: 3, height: 4)
        view.string = text; view.delegate = context.coordinator; view.setAccessibilityIdentifier("promptEditor")
        scroll.documentView = view; return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        if let view = scroll.documentView as? NSTextView, view.string != text { view.string = text }
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: OverlayTextEditor
        init(_ parent: OverlayTextEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) { if let view = notification.object as? NSTextView { parent.text = view.string } }
    }
}
/// Keep overflow affordances over the edge instead of shrinking the content.
struct OverlayScrollTreatment: NSViewRepresentable {
    var trailingScrollerInset: CGFloat = 0
    func makeNSView(context: Context) -> ScrollAnchor {
        let view = ScrollAnchor()
        view.trailingScrollerInset = trailingScrollerInset
        return view
    }
    func updateNSView(_ view: ScrollAnchor, context: Context) {
        view.trailingScrollerInset = trailingScrollerInset
        view.apply()
    }
    final class ScrollAnchor: NSView {
        var trailingScrollerInset: CGFloat = 0
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); apply() }
        func apply() {
            DispatchQueue.main.async { [weak self] in
                var ancestor = self?.superview
                while let view = ancestor {
                    if let scroll = view as? NSScrollView {
                        scroll.scrollerStyle = .overlay
                        scroll.autohidesScrollers = false
                        scroll.hasVerticalScroller = true
                        scroll.scrollerInsets.right = self?.trailingScrollerInset ?? 0
                        return
                    }
                    ancestor = view.superview
                }
            }
        }
    }
}
struct Studi0Field: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool
    var body: some View {
        TextField(placeholder, text: $text).textFieldStyle(.plain).focused($focused)
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(Studi0Theme.background).clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(focused ? accent : .white.opacity(0.1), lineWidth: focused ? 2 : 1))
    }
}
struct SetupView: View {
    @State private var trashCandidate: GenerationModel?
    @EnvironmentObject var studio: Studio
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text("Your model library.").font(Studi0Theme.font(size: 26, weight: .medium)); Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
            Text("Add supported models, compare their tradeoffs, and manage your picker.").foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Label("Draw Things", systemImage: "sparkles").font(Studi0Theme.font(size: 16, weight: .medium)); Spacer(); Text(studio.engineAvailable ? "ENGINE READY" : "SETUP NEEDED").font(.system(size: 10, design: .monospaced)).foregroundStyle(studio.engineAvailable ? accent : .secondary) }
                        if !studio.engineAvailable {
                            Text("Install the official Draw Things CLI separately, then reopen Stud0Gen. The existing model weights stay on your drive.").font(.caption).foregroundStyle(.secondary)
                            Link("Official engine installation guide ↗", destination: URL(string: "https://github.com/drawthingsai/draw-things-community")!).font(.caption)
                        }
                        Text("Existing weights stay in place. New Hugging Face models install into this library with their own recipe and provenance.").font(.caption).foregroundStyle(.secondary)
                        HStack { Studi0Field(placeholder: "Downloaded models folder", text: $studio.modelsRoot); Button("Choose…") { studio.chooseDrawThingsModels() } }.disabled(studio.busy || studio.downloading || studio.checking)
                        HStack {
                            Button("Add model folder…", systemImage: "plus") { studio.addModelFolder() }
                            Link("Browse Hugging Face ↗", destination: URL(string: "https://huggingface.co/models")!)
                        }.disabled(studio.busy || studio.downloading || studio.checking)
                        HuggingFaceImportView()
                        Link("Hugging Face → Draw Things import guide ↗", destination: URL(string: "https://huggingface.co/docs/hub/local-apps")!)
                        Text("Remove from picker keeps weights on disk. Open folder to manage files in Finder. Companion files can be shared by several models; sizes below must not be added together.").font(.caption).foregroundStyle(.secondary)
                        ForEach(ModelCatalog.all.filter { $0.backend == .drawThings }) { model in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: model.mediaKind == .image ? "photo" : "film").foregroundStyle(accent).frame(width: 18)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(model.name).font(Studi0Theme.font(size: 12, weight: .medium))
                                    Text(studio.modelStatus(model) + " · " + studio.modelStorage(model)).font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary).textSelection(.enabled)
                                    ModelGuideView(model: model)
                                    if let source = model.imported {
                                        Text("Original source download: \(ByteCountFormatter.string(fromByteCount: source.sourceBytes, countStyle: .file)) cached separately").font(.caption).foregroundStyle(.secondary)
                                        ImportedModelSettingsView(model: model)
                                    }
                                    DisclosureGroup("Required files (\(model.requiredFiles.count))") {
                                        ForEach(model.requiredFiles, id: \.self) { file in
                                            Text(file).font(.system(size: 10, design: .monospaced)).textSelection(.enabled)
                                        }
                                    }
                                    HStack {
                                        Link("Find on Hugging Face ↗", destination: model.huggingFaceURL)
                                        Button("Open folder") { studio.revealModel(model) }
                                        Button("Trash checkpoint…", role: .destructive) { trashCandidate = model }
                                            .disabled(studio.busy || studio.downloading || studio.checking || studio.modelStatus(model) != "Installed")
                                    }
                                }
                                Spacer()
                                VStack {
                                    Button("Use") { studio.selectModel(model.id); dismiss() }
                                    Button(studio.hiddenModelIDs.contains(model.id) ? "Add to picker" : "Remove from picker") {
                                        studio.setModelVisible(model, visible: studio.hiddenModelIDs.contains(model.id))
                                    }
                                }.disabled(studio.busy || studio.downloading || studio.checking)
                            }.padding(.vertical, 4)
                        }
                    }.padding(18).background(panelColor).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 12) {
                        Label("LTX 2.5 Fast · local video", systemImage: "film").font(Studi0Theme.font(size: 16, weight: .medium))
                        Text(studio.modelStatus(ModelCatalog.ltx25)).font(.caption).foregroundStyle(.secondary)
                        Text("Create clips up to 20 seconds, then use Extend on a finished video. Keep the model drive connected while generating.")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            if LTXInstallation.isReady {
                                Button("Use") { studio.selectModel(ModelCatalog.ltx25.id); dismiss() }
                                Button("Open model folder") { NSWorkspace.shared.open(LTXInstallation.models) }
                            }
                            let guide = studio.resources.appendingPathComponent("automation/ltx-video.md")
                            if FileManager.default.fileExists(atPath: guide.path) {
                                Button("Open setup guide") { NSWorkspace.shared.open(guide) }
                            }
                            Link("Model access ↗", destination: URL(string: "https://huggingface.co/Lightricks/LTX-2.5")!)
                        }
                    }.padding(18).background(panelColor).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 12) {
                        Label("MiniMax H3 · bundled native engine", systemImage: "cpu").font(Studi0Theme.font(size: 16, weight: .medium))
                        ModelGuideView(model: ModelCatalog.h3)
                        Text(studio.modelStorage(ModelCatalog.h3)).font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button(studio.hiddenModelIDs.contains("h3") ? "Add to picker" : "Remove from picker") { studio.setModelVisible(ModelCatalog.h3, visible: studio.hiddenModelIDs.contains("h3")) }
                            Button("Open folder") { studio.revealModel(ModelCatalog.h3) }
                        }.disabled(studio.busy || studio.downloading || studio.checking)
                        HStack { Studi0Field(placeholder: "Folder containing h3 and adapters", text: $studio.modelRoot); Button("Choose…") { studio.chooseModels() } }
                        Text(studio.missingDescription()).font(.caption).foregroundStyle(.secondary)
                        if (studio.downloading && !studio.importingModel) || studio.checking {
                            ProgressView(value: studio.downloadFraction)
                            HStack { Text(studio.downloadStatus).font(.caption).lineLimit(2); Spacer(); Button("Stop") { studio.stopDownload() } }
                        } else {
                            HStack {
                                Button("Download / repair H3") { studio.verifyModels(download: true) }.buttonStyle(Studi0ButtonStyle(prominent: true)).tint(primarySlate)
                                Button("Verify files") { studio.verifyModels(download: false) }
                            }.disabled(studio.modelRoot.isEmpty || studio.busy)
                            if !studio.downloadStatus.isEmpty { Text(studio.downloadStatus).font(.caption).foregroundStyle(.secondary) }
                        }
                        Link("H3 model license ↗", destination: URL(string: "https://huggingface.co/MiniMaxAI/MiniMax-H3/blob/main/LICENSE")!).font(.caption).foregroundStyle(.secondary)
                    }.padding(18).background(panelColor).clipShape(RoundedRectangle(cornerRadius: 12))
                }.padding(.trailing, 4).background(OverlayScrollTreatment())
            }
            HStack { Text("Models stay on your drive. No uploads or generation credits.").font(.caption).foregroundStyle(.secondary); Spacer(); Button("Open library") { NSWorkspace.shared.open(studio.library.root) } }
        }.confirmationDialog("Move checkpoint to Trash?", isPresented: Binding(get: { trashCandidate != nil }, set: { if !$0 { trashCandidate = nil } })) {
            Button("Move checkpoint to Trash", role: .destructive) {
                if let model = trashCandidate { studio.trashCheckpoint(model) }; trashCandidate = nil
            }
        } message: {
            Text("This removes \(trashCandidate?.filename ?? "the selected checkpoint") from the model folder. Shared encoders and VAEs are kept. Other apps using this checkpoint will need it restored from Trash.")
        }.padding(28).frame(width: 800, height: 720).background(Studi0Theme.background).font(Studi0Theme.font(size: 12)).tint(accent).buttonStyle(Studi0ButtonStyle())
    }
}
struct CreditsView: View {
    @EnvironmentObject var studio: Studio
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text("Made possible by open work.").font(Studi0Theme.font(size: 24, weight: .medium)); Spacer(); Button("Done") { dismiss() } }
            Text("Stud0Gen · \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development")\nA Studi0 app by Timothy Nice. Independent of the model and runtime authors.").font(Studi0Theme.font(size: 12)).foregroundStyle(.secondary)
            credit("Draw Things · Liu Liu & contributors", "Local image and video inference for the existing Draw Things model catalog.", "https://github.com/drawthingsai/draw-things-community")
            credit("MiniMax H3 · MiniMax", "Video and synchronized stereo audio model. Community License.", "https://huggingface.co/MiniMaxAI/MiniMax-H3")
            credit("h3-ncnn-vulkan · nihui", "Native inference runtime (Apache 2.0), with a local ExFAT paging initialization patch.", "https://github.com/nihui/h3-ncnn-vulkan")
            credit("ncnn · Tencent / nihui & contributors", "Neural network inference framework (BSD 3-Clause).", "https://github.com/Tencent/ncnn")
            credit("pi-H3 · Hansheng Chen & collaborators", "Four-step adapter; MiniMax H3 Community License.", "https://huggingface.co/Lakonik/pi-H3")
            credit("MoltenVK · Khronos & contributors", "Vulkan over Metal (Apache 2.0).", "https://github.com/KhronosGroup/MoltenVK")
            credit("FFmpeg · FFmpeg contributors", "This software uses FFmpeg under LGPL v2.1 or later for MP4 previews. Corresponding source and build instructions are included with the download.", "https://ffmpeg.org")
            Text("Also includes LLVM OpenMP, glslang, SPIRV-Tools, SPIRV-Headers, Vulkan-Headers, libvpx, libwebm, Opus, libpng, libjpeg-turbo, libwebp and zlib-ng. Qwen3-VL supplies the model’s text encoder. Full notices preserve the respective authors’ copyrights.").font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary)
            HStack { Button("All third-party notices") { NSWorkspace.shared.open(studio.resources.appendingPathComponent("Licenses")) }; Button("Source & build instructions") { NSWorkspace.shared.open(URL(string: "https://stud0gen.vercel.app/#credits")!) } }
        }.padding(30).frame(width: 700).background(Studi0Theme.background).font(Studi0Theme.font(size: 12)).tint(accent).buttonStyle(Studi0ButtonStyle())
    }
    func credit(_ title: String, _ detail: String, _ url: String) -> some View { VStack(alignment: .leading, spacing: 4) { Link(title + " ↗", destination: URL(string: url)! ).font(Studi0Theme.font(size: 13, weight: .medium)); Text(detail).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary) } }
}

/// Always available on selection; the same full guide is also exposed on hover.
struct ModelGuideView: View {
    let model: GenerationModel
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let source = model.imported {
                Text("Imported from \(source.repository) · \(source.profileID == "sd1" ? "SD 1.x" : "SDXL") family settings")
                    .font(Studi0Theme.font(size: 10)).foregroundStyle(accent)
                Text("Checkpoint-specific style and caveats: read the pinned model card.").font(.caption).foregroundStyle(.secondary)
                if let notes = source.notes, !notes.isEmpty { Text(notes).font(.caption).textSelection(.enabled) }
                Link("Model card & license ↗", destination: model.huggingFaceURL)
            }
            Text(model.strengths).font(Studi0Theme.font(size: 11))
            DisclosureGroup("Tradeoffs & limitations") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.weaknesses)
                    Text(model.limitations)
                    Text("Guidance describes this app's recipe. Quality, speed, and memory vary with your Mac and prompt.")
                }.font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary).padding(.top, 5)
            }
        }.help(model.guide).id(model.id)
    }
}
