import SwiftUI

struct QueueView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var cancelTarget: MobileJob?
    @State private var abandonTarget: MobileJob?
    @State private var result: MobileJob?
    @State private var deleteTarget: MobileJob?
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
                if store.jobs.isEmpty {
                    EmptyWorkspace(symbol: "square.3.layers.3d", title: "Ready when you are", detail: "Start with an idea in Studio. Your Mac runs one generation at a time.")
                    Button("Create something") { store.selectedTab = 0 }.buttonStyle(StudioAction())
                }
                ForEach(store.activeJobs) { record in jobCard(record) }
                if !store.jobs.filter({ !$0.active }).isEmpty {
                    SectionCaption(title: "Finished")
                    ForEach(store.jobs.filter { !$0.active }) { record in jobCard(record) }
                }
                if let notice = store.notice { Text(notice).font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted) }
            }.padding(20).frame(maxWidth: 740).frame(maxWidth: .infinity)
        }.refreshable { await store.refresh() }.scrollIndicators(.visible)
            .confirmationDialog("Cancel this generation on your Mac?", isPresented: Binding(get: { cancelTarget != nil }, set: { if !$0 { cancelTarget = nil } }), titleVisibility: .visible) {
                if let target = cancelTarget { Button("Cancel generation", role: .destructive) { Task { await store.cancel(target) }; cancelTarget = nil } }
            }
            .confirmationDialog("Stop retrying this request?", isPresented: Binding(get: { abandonTarget != nil }, set: { if !$0 { abandonTarget = nil } }), titleVisibility: .visible) {
                if let target = abandonTarget { Button("Stop retrying", role: .destructive) { store.stopRetrying(target); abandonTarget = nil } }
            } message: { Text("This does not cancel generation on your Mac. The request may already be running. Reconnect and check before starting the same idea again.") }
            .confirmationDialog("Remove from this device?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), titleVisibility: .visible) {
                if let target = deleteTarget {
                    Button(target.active ? "Cancel & remove" : "Remove", role: .destructive) {
                        Task { await store.remove(target) }; deleteTarget = nil
                    }
                }
            } message: { Text("Active requests are cancelled on your Mac first. Downloaded copies and this entry are removed from your phone. Original results stay on your Mac.") }
            .sheet(item: $result) { ResultView(record: $0) }
    }
    private func jobCard(_ record: MobileJob) -> some View {
        StudioCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    Group {
                        if let url = store.localURL(record) { MediaThumbnail(url: url, video: record.isVideo) }
                        else { RoundedRectangle(cornerRadius: 12).fill(StudioTheme.raised).overlay { Image(systemName: record.isVideo ? "video" : "photo").foregroundStyle(StudioTheme.muted) } }
                    }.frame(width: 70, height: 76).clipShape(RoundedRectangle(cornerRadius: 12))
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
                    if record.hasResult {
                        Button { result = record } label: { Label(store.localURL(record) == nil ? "View & download" : "View result", systemImage: "arrow.up.right") }.font(StudioTheme.font(12, weight: .medium))
                    }
                    if record.active {
                        Spacer()
                        Button("Cancel") { cancelTarget = record }.font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted).disabled(!store.connected || !store.authorized || store.busy)
                    } else if !record.hasResult {
                        Button("Reuse settings") { store.reuse(record) }.font(StudioTheme.font(12))
                    }
                }.frame(minHeight: 44)
                Button(role: .destructive) { deleteTarget = record } label: {
                    Label("Remove from device", systemImage: "trash")
                }.font(StudioTheme.font(11)).frame(minHeight: 44)
                    .disabled(store.busy || ((record.active || !record.confirmed) && (!store.connected || !store.authorized)))
                if !record.confirmed {
                    Button("Stop retrying…", role: .destructive) { abandonTarget = record }.font(StudioTheme.font(11)).frame(minHeight: 44)
                }
                }
            }
        }
    }
}
