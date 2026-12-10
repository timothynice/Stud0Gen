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
    private var draftModel: GenerationModel? { !studio.model.isVideo ? studio.model : imageModels.first { $0.id == "flux2-klein" } ?? imageModels.first }
    private var timing: String {
        guard let model = draftModel else { return "Choose an image model first." }
        let samples = studio.items.filter { $0.modelID == model.id && $0.state == "Completed" && $0.width == 768 && $0.height == 768 && $0.steps == model.defaultSteps && $0.elapsed > 0 }.prefix(8).map(\.elapsed).sorted()
        guard !samples.isEmpty else { return "Time estimate available after matching 768 × 768 drafts finish on this Mac." }
        let total = samples[samples.count / 2] * Double(count)
        return "About \(Int(ceil(total / 60))) min for \(count) drafts · based on \(samples.count) matching local runs. Loading times vary."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Explore → Refine → Finish").font(.title2)
                    Text("Compare directions before committing to a final render.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
            }
            HStack {
                Picker("Drafts", selection: $count) { Text("2 directions").tag(2); Text("4 directions").tag(4) }.frame(width: 230)
                Text(draftModel?.name ?? "No image model").foregroundStyle(.secondary)
                Spacer()
                Button("Explore current prompt") { explore() }
                    .disabled(draftModel == nil || studio.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || studio.downloading || studio.checking)
            }
            Text("Uses the composer’s prompt with different seeds, a 768 × 768 canvas and the model’s recommended steps. Jobs run one at a time.").font(.caption).foregroundStyle(.secondary)
            Text(timing).font(.caption)
            if !sessions.isEmpty {
                Picker("Session", selection: $sessionID) {
                    Text("Choose a session").tag(Optional<UUID>.none)
                    ForEach(sessions) { session in Text(String(session.prompt.prefix(65))).tag(Optional(session.id)) }
                }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(candidates) { job in
                        VStack(alignment: .leading, spacing: 8) {
                            Button { chosen = job.id; studio.selected = job.id } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04))
                                    if let image = NSImage(contentsOfFile: job.preview), job.state == "Completed" {
                                        Image(nsImage: image).resizable().scaledToFit()
                                    } else { Text(job.detail).foregroundStyle(.secondary).padding() }
                                }.frame(height: 205).clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(chosen == job.id ? Color.yellow : .clear, lineWidth: 2))
                            }.buttonStyle(.plain)
                            Text("Seed \(job.seed) · \(job.state)").font(.caption)
                            Text(job.prompt).font(.caption).lineLimit(2)
                            if ["Queued", "Generating", "Converting"].contains(job.state) {
                                Button("Cancel draft", role: .destructive) { cancelDraft(job.id) }.font(.caption)
                            }
                        }
                    }
                }.padding(3)
                if candidates.isEmpty { Text("Your draft directions will appear here. You can close this panel while they render.").foregroundStyle(.secondary).padding(40) }
            }.background(OverlayScrollTreatment())
            if let winner {
                HStack {
                    Button("Reuse settings") { studio.reuse(winner); dismiss() }
                    Button("Refine this image") { refine(winner); dismiss() }
                        .disabled(winner.state != "Completed" || !winner.model.supportsInputImage)
                    Button("Finish at model defaults") { finish(winner); dismiss() }.disabled(winner.state != "Completed")
                    Button("Animate this image") { animate(winner); dismiss() }
                        .disabled(winner.state != "Completed" || !studio.models.contains { $0.isVideo && $0.supportsInputImage })
                }
                Text("Refine and Animate load the composer for your next prompt. Higher resolution can change composition; reference conditioning does not guarantee identity.").font(.caption).foregroundStyle(.secondary)
            }
            if let receiptError { Text(receiptError).foregroundStyle(.orange).font(.caption) }
        }.padding(24).frame(minWidth: 780, minHeight: 650)
            .onAppear { load() }
            .onReceive(queueTimer) { _ in queueRefresh &+= 1 }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: receiptURL.path) else { return }
        do {
            sessions = try JSONDecoder().decode([ExplorationSession].self, from: Data(contentsOf: receiptURL))
            sessionID = sessions.first?.id
        } catch { receiptError = "Could not read exploration sessions. Existing receipts were preserved: \(error.localizedDescription)" }
    }
    private func explore() {
        guard receiptError == nil, let model = draftModel else { return }
        let baseSeed = UInt32(studio.seed) ?? 42
        let jobs = (0..<count).map { offset in
            Generation(prompt: studio.prompt, width: 768, height: 768, frames: 1, seed: baseSeed &+ UInt32(offset), mode: "Fast · 4 steps", modelID: model.id, negativePrompt: model.supportsNegativePrompt ? studio.negativePrompt : "", steps: model.defaultSteps, guidance: model.defaultGuidance, fps: model.fps, inputImage: model.supportsInputImage ? studio.inputImage : "")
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
        guard let model = studio.models.first(where: { $0.id == "ltx23-distilled-i8" }) ?? studio.models.first(where: { $0.isVideo && $0.supportsInputImage }) else { return }
        studio.selectModel(model.id)
        studio.prompt = job.prompt + " Gentle natural movement, subtle camera motion."
        studio.inputImage = job.output
    }
}
