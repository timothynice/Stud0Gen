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
        StudioCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    RoundedRectangle(cornerRadius: 12).fill(StudioTheme.raised)
                        .overlay { Image(systemName: record.isVideo ? "video" : "photo").foregroundStyle(StudioTheme.muted) }
                        .frame(width: 70, height: 76)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(record.request.prompt).font(StudioTheme.font(13, weight: .medium)).lineLimit(3)
                        Text(store.models.first(where: { $0.id == record.request.modelID })?.name ?? record.request.modelID)
                            .font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted).lineLimit(1)
                    }
                }
                HStack(spacing: 8) {
                    if record.active && store.connected { ProgressView().controlSize(.small).tint(StudioTheme.yellow) }
                    Text(record.confirmed ? record.status.state : "Needs confirmation").font(StudioTheme.font(12, weight: .medium)).foregroundStyle(StudioTheme.yellow)
                    Spacer()
                    if let position = record.status.queuePosition { Text("Queue \(position)").font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted) }
                }
                if !record.status.detail.isEmpty { Text(record.status.detail).font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted).lineLimit(4) }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        if !record.confirmed {
                            Button("Resume this request") { Task { await store.submit(record) } }.font(StudioTheme.font(12, weight: .medium)).disabled(!store.connected || !store.authorized || store.busy)
                        }
                        Spacer()
                        Button("Cancel") { confirm(.cancel, for: record) }.font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted).disabled(!store.connected || !store.authorized || store.busy)
                    }.frame(minHeight: 44)
                    Button(role: .destructive) { confirm(.remove, for: record) } label: {
                        Label("Remove from device", systemImage: "trash")
                    }.font(StudioTheme.font(11)).frame(minHeight: 44)
                        .disabled(store.busy || ((record.active || !record.confirmed) && (!store.connected || !store.authorized)))
                    if !record.confirmed {
                        Button("Stop retrying…", role: .destructive) { confirm(.abandon, for: record) }.font(StudioTheme.font(11)).frame(minHeight: 44)
                    }
                }
            }
        }
    }
}
