import SwiftUI
import H3Core

struct ModelDropdown: View {
    @EnvironmentObject private var studio: Studio
    @State private var expanded = false
    @State private var previewID: String?
    @FocusState private var focusedModelID: String?

    private var orderedModels: [GenerationModel] {
        studio.models.filter { $0.mediaKind == .image } + studio.models.filter { $0.mediaKind == .video }
    }

    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: 11) {
                modelIcon(studio.model.mediaKind)
                VStack(alignment: .leading, spacing: 3) {
                    Text(studio.model.name)
                        .font(Studi0Theme.font(size: 12, weight: .medium))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(studio.model.isVideo ? "Video model" : "Image model")
                        .font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(Studi0Theme.secondary.opacity(0.7))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Studi0Theme.brand.opacity(expanded ? 0.5 : 0.16)))
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(Studi0ButtonStyle())
        .disabled(studio.busy)
        .accessibilityIdentifier("modelDropdown")
        .accessibilityLabel("Model")
        .accessibilityValue("\(studio.model.name), \(studio.model.isVideo ? "Video model" : "Image model")")
        .accessibilityHint("Opens image and video model choices")
        .help(studio.model.guide)
        .popover(isPresented: $expanded, arrowEdge: .trailing) {
            HStack(alignment: .top, spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            modelSection(.image, title: "Image models")
                            Divider().padding(.horizontal, 8)
                            modelSection(.video, title: "Video models")
                        }.padding(12).background(OverlayScrollTreatment())
                    }.frame(width: 310, height: 470)
                        .onAppear {
                            previewID = studio.modelID
                            proxy.scrollTo(studio.modelID, anchor: .center)
                            focusedModelID = studio.modelID
                        }
                        .onChange(of: focusedModelID) { _, id in
                            if let id { previewID = id; proxy.scrollTo(id) }
                        }
                        .onMoveCommand { direction in
                            guard direction == .up || direction == .down,
                                  let index = orderedModels.firstIndex(where: { $0.id == focusedModelID }) else { return }
                            let next = index + (direction == .down ? 1 : -1)
                            if orderedModels.indices.contains(next) { focusedModelID = orderedModels[next].id }
                        }
                }
                Divider()
                modelDetails.frame(width: 270, height: 470)
            }.background(Studi0Theme.card).preferredColorScheme(.dark)
                .onExitCommand { expanded = false }
        }
        .onChange(of: studio.busy) { _, busy in
            if busy { expanded = false }
        }
    }

    @ViewBuilder private func modelSection(_ kind: MediaKind, title: String) -> some View {
        let choices = studio.models.filter { $0.mediaKind == kind }
        if !choices.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Image(systemName: kind == .image ? "photo" : "film")
                        .foregroundStyle(Studi0Theme.brand)
                    Text(title.uppercased()).tracking(1)
                    Spacer()
                    Text("\(choices.count)").monospacedDigit()
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.vertical, 7)

                ForEach(choices) { model in
                    Button {
                        guard !studio.busy else { return }
                        previewID = model.id
                        focusedModelID = model.id
                    } label: {
                        HStack(spacing: 11) {
                            modelIcon(kind)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(model.name)
                                    .font(Studi0Theme.font(size: 12, weight: .medium))
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(kind == .image ? "PNG image" : "\(model.fps) fps video")
                                    .font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Studi0Theme.brand)
                                .opacity(studio.modelID == model.id ? 1 : 0)
                        }
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 8).padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Studi0Theme.brand.opacity(previewID == model.id ? 0.1 : 0))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(Studi0ButtonStyle())
                    .focusable()
                    .focused($focusedModelID, equals: model.id)
                    .id(model.id)
                    .help(model.guide)
                    .accessibilityHint("Preview strengths, tradeoffs and limitations; use the Select model button to confirm")
                    .accessibilityIdentifier("modelChoice-\(model.id)")
                    .accessibilityAddTraits(studio.modelID == model.id ? .isSelected : [])
                }
            }
        }
    }

    private var previewModel: GenerationModel { studio.models.first { $0.id == previewID } ?? studio.model }
    private var modelDetails: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MODEL DETAILS").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text(previewModel.name).font(Studi0Theme.font(size: 14, weight: .medium))
                    Text(studio.modelStatus(previewModel)).font(.caption).foregroundStyle(Studi0Theme.brand)
                    detail("Best for", previewModel.strengths, icon: "sparkles")
                    detail("Tradeoffs", previewModel.weaknesses, icon: "slider.horizontal.3")
                    detail("Limitations", previewModel.limitations, icon: "info.circle")
                    if let source = previewModel.imported {
                        Text("Imported from \(source.repository). Check the pinned model card for checkpoint-specific caveats.").font(.caption).foregroundStyle(.secondary)
                        if let notes = source.notes { Text(notes).font(.caption).foregroundStyle(.secondary) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).background(OverlayScrollTreatment())
            }
            Divider()
            Button(previewModel.id == studio.modelID ? "Keep current model" : "Select model") {
                guard !studio.busy else { return }
                if previewModel.id != studio.modelID { studio.selectModel(previewModel.id) }
                expanded = false
            }.buttonStyle(Studi0ButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("confirmModelSelection")
            Text("Browse with ↑ ↓. Selection changes only when confirmed.").font(.system(size: 10)).foregroundStyle(.secondary)
        }.padding(16)
    }
    private func detail(_ title: String, _ text: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: icon).font(Studi0Theme.font(size: 11, weight: .medium)).foregroundStyle(Studi0Theme.brand)
            Text(text).font(Studi0Theme.font(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func modelIcon(_ kind: MediaKind) -> some View {
        Image(systemName: kind == .image ? "photo" : "film")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Studi0Theme.brand)
            .frame(width: 30, height: 30)
            .background(Studi0Theme.brand.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .accessibilityHidden(true)
    }
}
