import SwiftUI

struct QueueView: View {
    @EnvironmentObject private var store: WorkspaceStore
    private enum Action {
        case cancel, abandon, remove
        var title: String {
            switch self {
            case .cancel: "Cancel this generation on your Mac?"
            case .abandon: "Stop retrying this request?"
            case .remove: "Cancel and remove this job?"
            }
        }
        var label: String {
            switch self {
            case .cancel: "Cancel generation"
            case .abandon: "Stop retrying"
            case .remove: "Cancel & remove"
            }
        }
        var detail: String {
            switch self {
            case .cancel: "Generation for this request will stop."
            case .abandon: "The request may already be running on your Mac. Reconnect and check before starting it again."
            case .remove: "The request will be cancelled on your Mac and removed from this device."
            }
        }
    }
    @State private var pendingAction: Action = .cancel
    @State private var target: MobileJob?
    @State private var confirming = false

    private func confirm(_ action: Action, for record: MobileJob) {
        pendingAction = action; target = record; confirming = true
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("On your Mac").font(StudioTheme.font(28, weight: .semibold))
                Text("Generation continues when you leave the app.").font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted)
                if store.busy {
                    HStack(spacing: 12) {
                        ProgressView().tint(StudioTheme.yellow)
                        Text(store.activity).font(StudioTheme.font(12))
                        if let progress = store.transferProgress { Text(progress, format: .percent.precision(.fractionLength(0))).font(.caption.monospacedDigit()) }
                    }
                    if let progress = store.transferProgress { ProgressView(value: progress).tint(StudioTheme.yellow) }
                }
                if !store.connected && !store.activeJobs.isEmpty {
                    Label("Reconnect to check live progress. Your Mac may still be generating.", systemImage: "wifi.slash").font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted)
                }
                if store.activeJobs.isEmpty {
                    EmptyWorkspace(symbol: "square.3.layers.3d", title: "Ready when you are", detail: "Start with an idea in Studio. Your Mac runs one generation at a time.")
                    Button("Create something") { store.selectedTab = 0 }.buttonStyle(StudioAction())
                }
                ForEach(store.activeJobs) { record in jobCard(record) }
                if let notice = store.notice { Text(notice).font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted) }
            }.padding(20).frame(maxWidth: 740).frame(maxWidth: .infinity)
        }.refreshable { await store.refresh() }.scrollIndicators(.visible)
            .alert(pendingAction.title, isPresented: $confirming, presenting: target) { target in
                Button(pendingAction.label, role: .destructive) {
                    switch pendingAction {
                    case .cancel: Task { await store.cancel(target) }
                    case .abandon: store.stopRetrying(target)
                    case .remove: Task { await store.remove(target) }
                    }
                }
                Button("Keep", role: .cancel) {}
            } message: { target in
                Text("“\(target.request.prompt.prefix(100))”\n\n\(pendingAction.detail)")
            }
    }
    private func jobCard(_ record: MobileJob) -> some View {
        let request = record.request
        let model = store.models.first { $0.id == request.modelID }
        let reference = store.referenceURL(record)
        let canManage = store.connected && store.authorized && !store.busy
        let fps = model?.fps ?? GenerationPresets.frameRate(request.modelID)
        return StudioCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    if store.connected && record.confirmed { ProgressView().controlSize(.small).tint(StudioTheme.yellow) }
                    Text(record.confirmed ? record.status.state : "Needs confirmation")
                        .font(StudioTheme.font(12, weight: .medium)).foregroundStyle(StudioTheme.yellow)
                    Spacer()
                    if let position = record.status.queuePosition { Pill(text: "Queue \(position)") }
                }
                VStack(alignment: .leading, spacing: 7) {
                    Label(model?.name ?? request.modelID, systemImage: record.isVideo ? "video" : "photo")
                        .font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                    Text(request.prompt).font(StudioTheme.font(14, weight: .medium))
                    if !request.negativePrompt.isEmpty {
                        Text("Negative prompt: \(request.negativePrompt)").font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                    }
                }
                if request.referenceID != nil {
                    HStack {
                        if let url = reference {
                            MediaThumbnail(url: url, video: false).frame(width: 68, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        Label(record.isVideo ? (reference == nil ? "Start image attached on Mac" : "Start image") : (reference == nil ? "Reference attached on Mac" : "Reference image"), systemImage: "photo")
                            .font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                    }
                }
                VStack(spacing: 6) {
                    if let inputs = request.videoInputs {
                        if inputs.endReferenceID != nil { setting("End image", "Attached") }
                        if !inputs.keyframes.isEmpty { setting("Keyframes", inputs.keyframes.map { String($0.frameIndex) }.joined(separator: ", ")) }
                        setting("Audio", inputs.audio ? "On" : "Off")
                        setting("Camera", (inputs.cameraMotion ?? "none").replacingOccurrences(of: "_", with: " ").capitalized)
                    }
                    if let seconds = request.extendSeconds {
                        setting("Operation", "Extend video by \(seconds) s")
                    } else {
                        if let width = request.width, let height = request.height { setting("Canvas", "\(width) × \(height)") }
                        if let frames = request.frames, record.isVideo {
                            setting("Duration", "\(GenerationPresets.durationLabel(frames, modelID: request.modelID, fps: fps)) · \(frames) frames · \(fps) fps")
                        }
                    }
                    if let steps = request.steps { setting("Steps", String(steps)) }
                    if let guidance = request.guidance { setting("Guidance", guidance.formatted()) }
                    if let seed = request.seed { setting("Seed", String(seed)) }
                }.padding(12).background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: 10))
                if !record.status.detail.isEmpty {
                    Text(record.status.detail).font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted).lineLimit(4)
                }
                Divider().overlay(StudioTheme.line)
                if !record.confirmed {
                    Button("Resume this request") { Task { await store.submit(record) } }
                        .buttonStyle(StudioAction(primary: true)).disabled(!canManage)
                }
                HStack {
                    Button("Cancel", role: .destructive) { confirm(.cancel, for: record) }
                        .font(StudioTheme.font(12, weight: .medium)).frame(minHeight: 44).disabled(!canManage)
                    Spacer()
                    Menu {
                        Button("Cancel and remove", systemImage: "trash", role: .destructive) {
                            confirm(.remove, for: record)
                        }.disabled(!canManage)
                        if !record.confirmed {
                            Button("Stop retrying…", role: .destructive) { confirm(.abandon, for: record) }
                        }
                    } label: {
                        Label("More actions", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                            .font(.system(size: 20)).frame(width: 44, height: 44)
                    }
                }
            }.textSelection(.enabled)
        }
    }
    private func setting(_ name: String, _ value: String) -> some View {
        LabeledContent(name, value: value)
            .font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
    }
}
