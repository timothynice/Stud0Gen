import SwiftUI
import Combine
import H3Core

/// A compact comparison workspace. Session receipts preserve the relationship between drafts.
struct ExplorationSession: Codable, Identifiable {
    var id = UUID()
    var created = Date()
    var prompt: String
    var generationIDs: [UUID]
    var parentID: UUID?
    var drafts: [Generation]?
}

struct ExplorePanel: View {
    @ObservedObject var studio: Studio
    @Environment(\.dismiss) private var dismiss
    @State private var count = 2
    @State private var draftModelID: String?
    @State private var modelPickerPresented = false
    @State private var sessions: [ExplorationSession] = []
    @State private var chosen: UUID?
    @State private var sessionID: UUID?
    @State private var receiptError: String?
    @State private var queueRefresh = 0
    private let queueTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var receiptURL: URL { studio.library.root.appendingPathComponent("explorations.json") }
    private var candidates: [Generation] {
        guard let session = sessions.first(where: { $0.id == sessionID }) else { return [] }
        _ = queueRefresh
        let store = ControlStore(root: studio.library.root)
        return session.generationIDs.map { id in
            if let actual = studio.items.first(where: { $0.id == id }) { return actual }
            let status = try? store.status(id: id)
            let request = try? store.readRequest(at: store.requestURL(id: id))
            var placeholder = session.drafts?.first(where: { $0.id == id })
                ?? request.flatMap { try? $0.generation() }
                ?? Generation(prompt: session.prompt, modelID: status?.modelID ?? "sdxl")
            placeholder.id = id
            placeholder.state = status?.state ?? "Unavailable"
            placeholder.detail = status.map { value in
                if let position = value.queuePosition { return "Queued · position \(position)" }
                return value.detail.isEmpty ? value.state : value.detail
            } ?? "No queue receipt or library item remains for this draft."
            return placeholder
        }
    }
    private var winner: Generation? { candidates.first { $0.id == chosen } }
    private var imageModels: [GenerationModel] { studio.models.filter { !$0.isVideo } }
    private var draftModel: GenerationModel? {
        imageModels.first { $0.id == draftModelID }
            ?? (!studio.model.isVideo ? studio.model : imageModels.first { $0.id == "flux2-klein" } ?? imageModels.first)
    }
    private var submissionIssue: String? {
        if receiptError != nil { return "Resolve the session receipt error before starting another exploration." }
        guard let model = draftModel else { return "Add an image model in Model setup to explore directions." }
        guard studio.modelStatus(model) == "Installed", studio.engineAvailable else { return "Install this model and the local engine in Model setup first." }
        guard !studio.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "Add a prompt to explore your first directions." }
        if studio.prompt.utf8.count > 8000 { return "Keep the prompt under 8,000 bytes." }
        if studio.downloading || studio.checking { return "Wait for model setup to finish." }
        if model.supportsInputImage && !studio.inputImage.isEmpty && !FileManager.default.fileExists(atPath: studio.inputImage) { return "The composer's reference image is missing. Choose it again." }
        return nil
    }
    private func hasOutput(_ job: Generation) -> Bool {
        job.state == "Completed" && !job.output.isEmpty && FileManager.default.fileExists(atPath: job.output)
    }
    private var timing: String {
        guard let model = draftModel else { return "Choose an image model first." }
        let samples = studio.items.filter { $0.modelID == model.id && $0.state == "Completed" && $0.width == 768 && $0.height == 768 && $0.steps == model.defaultSteps && $0.elapsed > 0 }.prefix(8).map(\.elapsed).sorted()
        guard !samples.isEmpty else { return "Time estimate available after matching 768 × 768 drafts finish on this Mac." }
        let total = samples[samples.count / 2] * Double(count)
        return "About \(Int(ceil(total / 60))) min for \(count) drafts · based on \(samples.count) matching local runs. Loading times vary."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            HStack(alignment: .top, spacing: 0) {
                composer.frame(width: 264)
                Divider()
                comparison
            }
            Divider()
            nextSteps
        }
        .frame(width: 960, height: 760)
        .background(Studi0Theme.background)
        .foregroundStyle(.primary)
        .font(Studi0Theme.font(size: 12))
        .tint(accent)
        .buttonStyle(Studi0ButtonStyle())
        .onAppear { load() }
        .onReceive(queueTimer) { _ in queueRefresh &+= 1 }
        .onChange(of: sessionID) { _, _ in chosen = nil }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "square.grid.2x2").font(.system(size: 24)).foregroundStyle(accent)
                .frame(width: 48, height: 48).background(accent.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text("Explore & compare").font(Studi0Theme.font(size: 23, weight: .medium))
                Text("Find a direction. Refine the one you love.").foregroundStyle(.secondary)
            }
            Spacer()
            Button("Done", systemImage: "xmark") { dismiss() }.keyboardShortcut(.cancelAction)
        }.padding(24)
    }

    private var composer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                eyebrow("YOUR STARTING POINT")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Prompt").font(Studi0Theme.font(size: 12, weight: .medium))
                    TextEditor(text: $studio.prompt)
                        .font(Studi0Theme.font(size: 12)).scrollContentBackground(.hidden)
                        .padding(8).frame(height: 134)
                        .background(Studi0Theme.background).clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.08)))
                        .accessibilityLabel("Exploration prompt")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Image model").font(Studi0Theme.font(size: 12, weight: .medium))
                    modelPicker
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Directions").font(Studi0Theme.font(size: 12, weight: .medium))
                    HStack(spacing: 8) {
                        ForEach([2, 4], id: \.self) { value in
                            Button { count = value } label: {
                                Text("\(value) drafts").frame(maxWidth: .infinity).padding(.vertical, 8)
                                    .foregroundStyle(count == value ? accent : .secondary)
                                    .background(count == value ? accent.opacity(0.12) : Studi0Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(count == value ? accent.opacity(0.5) : .clear))
                            }.accessibilityAddTraits(count == value ? .isSelected : [])
                        }
                    }
                }
                Text("768 × 768 · \(draftModel?.defaultSteps ?? 0) steps\nDifferent seeds, one job at a time.").foregroundStyle(.secondary).font(Studi0Theme.font(size: 11))
                if draftModel?.supportsInputImage == true && !studio.inputImage.isEmpty {
                    Label("Uses your composer reference", systemImage: "photo").font(Studi0Theme.font(size: 11)).foregroundStyle(accent)
                }
                Text(timing).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary)
                Button { explore() } label: {
                    Label("Explore \(count) directions", systemImage: "sparkles").frame(maxWidth: .infinity).padding(.vertical, 7)
                }.buttonStyle(Studi0ButtonStyle(prominent: true)).disabled(submissionIssue != nil)
                if let submissionIssue { Text(submissionIssue).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary) }
                receiptWarning
            }.padding(20).background(OverlayScrollTreatment())
        }.background(Studi0Theme.sidebar)
    }

    private var modelPicker: some View {
        Button { modelPickerPresented.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: "photo").foregroundStyle(accent)
                Text(draftModel?.name ?? "Choose an image model").font(Studi0Theme.font(size: 12, weight: .medium)).lineLimit(2)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(Studi0Theme.background).clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(modelPickerPresented ? 0.5 : 0.16)))
        }
        .accessibilityLabel("Exploration image model")
        .accessibilityValue(draftModel?.name ?? "None")
        .accessibilityIdentifier("exploreModelDropdown")
        .popover(isPresented: $modelPickerPresented, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 14) {
                eyebrow("IMAGE MODELS")
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(imageModels) { model in
                                Button {
                                    if draftModel?.id == model.id {
                                        modelPickerPresented = false
                                    } else {
                                        draftModelID = model.id
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "photo").foregroundStyle(accent)
                                            .frame(width: 30, height: 30).background(accent.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 7))
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(model.name).font(Studi0Theme.font(size: 12, weight: .medium))
                                            Text(studio.modelStatus(model)).font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 6)
                                        Image(systemName: "checkmark").foregroundStyle(accent).opacity(draftModel?.id == model.id ? 1 : 0)
                                    }
                                    .multilineTextAlignment(.leading)
                                    .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(accent.opacity(draftModel?.id == model.id ? 0.1 : 0))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                                .id(model.id)
                                .help(model.guide)
                                .accessibilityIdentifier("exploreModelChoice-\(model.id)")
                                .accessibilityAddTraits(draftModel?.id == model.id ? .isSelected : [])
                                .accessibilityHint("Select immediately. Click the selected model again to close.")
                            }
                        }.background(OverlayScrollTreatment())
                    }.frame(maxHeight: 300)
                        .onAppear { if let id = draftModel?.id { proxy.scrollTo(id, anchor: .center) } }
                }
                if let selected = draftModel {
                    Divider()
                    Text(selected.strengths).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                Text("Click to use a model. Click it again or outside to close.")
                    .font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
            }
            .padding(16).frame(width: 350).background(Studi0Theme.card)
            .font(Studi0Theme.font(size: 12)).tint(accent).buttonStyle(Studi0ButtonStyle()).preferredColorScheme(.dark)
            .onExitCommand { modelPickerPresented = false }
        }
    }

    @ViewBuilder private var receiptWarning: some View {
        if let message = receiptError {
            Label(message, systemImage: "exclamationmark.triangle").font(Studi0Theme.font(size: 11)).foregroundStyle(.orange)
            Button("Retry reading sessions") { receiptError = nil; load() }
        }
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                eyebrow("DIRECTIONS")
                Spacer()
                if !sessions.isEmpty {
                    Menu {
                        ForEach(sessions) { session in
                            Button { sessionID = session.id } label: {
                                Text("\(session.created.formatted(date: .abbreviated, time: .shortened)) · \(session.prompt.prefix(55))")
                            }
                        }
                    } label: { Label("Recent explorations (\(sessions.count))", systemImage: "clock.arrow.circlepath") }
                }
            }
            if let session = sessions.first(where: { $0.id == sessionID }) {
                Text(session.prompt).lineLimit(2).foregroundStyle(.secondary)
            }
            ScrollView {
                if candidates.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "square.stack.3d.up").font(.system(size: 38, weight: .light)).foregroundStyle(accent)
                        Text("A few possibilities. One clear direction.").font(Studi0Theme.font(size: 17, weight: .medium))
                        Text("Start with a prompt, then select a draft to refine, finish or animate. Your explorations stay here when you close this window.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 370)
                    }.frame(maxWidth: .infinity).padding(.vertical, 100)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        ForEach(Array(candidates.enumerated()), id: \.element.id) { index, job in
                            draftCard(job, number: index + 1)
                        }
                    }.padding(3)
                }
            }.background(OverlayScrollTreatment())
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func draftCard(_ job: Generation, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Button { chosen = job.id; studio.selected = job.id } label: {
                ZStack {
                    Studi0Theme.sidebar
                    if job.state == "Completed", let image = NSImage(contentsOfFile: job.preview.isEmpty ? job.output : job.preview) {
                        Image(nsImage: image).resizable().scaledToFit()
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: ["Queued", "Generating", "Converting"].contains(job.state) ? "hourglass" : "photo")
                                .font(.system(size: 24)).foregroundStyle(accent)
                            Text(job.detail).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(4)
                        }.padding(16)
                    }
                    VStack { HStack { Spacer(); if chosen == job.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(accent).padding(10) } }; Spacer() }
                }.frame(height: 192).clipShape(RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(.plain).accessibilityLabel("Select direction \(number), \(job.state)")
                .accessibilityAddTraits(chosen == job.id ? .isSelected : [])
            HStack {
                Text("Direction \(number)").font(Studi0Theme.font(size: 12, weight: .medium))
                Spacer()
                Text(job.state).font(Studi0Theme.font(size: 10)).foregroundStyle(job.state == "Completed" ? accent : .secondary)
            }
            HStack {
                Text("Seed \(job.seed)").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                Spacer()
                if ["Queued", "Generating", "Converting"].contains(job.state) {
                    Button("Cancel", role: .destructive) { cancelDraft(job.id) }.font(Studi0Theme.font(size: 10))
                }
            }
        }.padding(10).background(Studi0Theme.card).clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(chosen == job.id ? accent.opacity(0.65) : .white.opacity(0.06), lineWidth: 1))
    }

    private var nextSteps: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let winner {
                HStack {
                    Label("Selected · seed \(winner.seed)", systemImage: "checkmark.circle.fill").foregroundStyle(accent)
                    Spacer()
                    Button("Reuse settings") { studio.reuse(winner); dismiss() }
                    Button("Refine", systemImage: "slider.horizontal.3") { refine(winner); dismiss() }
                        .disabled(!hasOutput(winner) || !winner.model.supportsInputImage)
                    Button("Finish", systemImage: "sparkles") { finish(winner); dismiss() }
                        .buttonStyle(Studi0ButtonStyle(prominent: true)).disabled(!hasOutput(winner))
                    Button("Animate", systemImage: "video") { animate(winner); dismiss() }
                        .disabled(!hasOutput(winner) || !studio.models.contains { $0.isVideo && $0.supportsInputImage && studio.modelStatus($0) == "Installed" })
                }
                Text("Next steps open the composer. Finish restores model defaults; a reference helps guide composition but may change it.")
                    .font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
            } else {
                Label("Select a direction to continue in the composer.", systemImage: "cursorarrow.click").foregroundStyle(.secondary)
                Text("You can close this workspace while drafts render.").font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 24).padding(.vertical, 17).frame(maxWidth: .infinity, alignment: .leading).background(Studi0Theme.sidebar)
    }

    private func eyebrow(_ title: String) -> some View {
        Text(title).font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(1.4).foregroundStyle(.secondary)
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: receiptURL.path) else { return }
        do {
            sessions = try JSONDecoder().decode([ExplorationSession].self, from: Data(contentsOf: receiptURL))
            sessionID = sessions.first?.id
        } catch { receiptError = "Could not read exploration sessions. Existing receipts were preserved: \(error.localizedDescription)" }
    }
    private func explore() {
        guard submissionIssue == nil, let model = draftModel else { return }
        let baseSeed = UInt32(studio.seed) ?? UInt32.random(in: 0...UInt32.max)
        let jobs = (0..<count).map { offset in
            Generation(prompt: studio.prompt, width: 768, height: 768, frames: 1, seed: baseSeed &+ UInt32(offset), mode: "Explore · \(model.defaultSteps) steps", modelID: model.id, negativePrompt: model.supportsNegativePrompt ? studio.negativePrompt : "", steps: model.defaultSteps, guidance: model.defaultGuidance, fps: model.fps, inputImage: model.supportsInputImage ? studio.inputImage : "")
        }
        let session = ExplorationSession(prompt: studio.prompt, generationIDs: jobs.map(\.id), parentID: chosen, drafts: jobs)
        do {
            let updated = [session] + sessions
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(updated).write(to: receiptURL, options: .atomic)
            if studio.enqueueGenerations(jobs) {
                sessions = updated; sessionID = session.id; chosen = nil
            } else {
                try encoder.encode(sessions).write(to: receiptURL, options: .atomic)
            }
        } catch { receiptError = "Could not save this exploration: \(error.localizedDescription)" }
    }
    private func cancelDraft(_ id: UUID) {
        do {
            try ControlStore(root: studio.library.root).writeRequest(ControlRequest(action: .cancel, targetID: id))
            studio.pollAgentControl()
            queueRefresh &+= 1
        } catch { studio.error = "Could not cancel draft: \(error.localizedDescription)" }
    }
    private func refine(_ job: Generation) {
        studio.reuse(job)
        studio.inputImage = job.output
    }
    private func finish(_ job: Generation) {
        studio.reuse(job)
        studio.resolution = "\(job.model.defaultWidth) × \(job.model.defaultHeight)"
        studio.steps = job.model.defaultSteps
        if job.model.supportsInputImage { studio.inputImage = job.output }
    }
    private func animate(_ job: Generation) {
        guard let model = studio.models.first(where: { $0.id == "ltx23-distilled-i8" && studio.modelStatus($0) == "Installed" }) ?? studio.models.first(where: { $0.isVideo && $0.supportsInputImage && studio.modelStatus($0) == "Installed" }) else { return }
        studio.selectModel(model.id)
        studio.prompt = job.prompt + " Gentle natural movement, subtle camera motion."
        studio.inputImage = job.output
    }
}
