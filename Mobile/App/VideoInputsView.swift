import SwiftUI
import UniformTypeIdentifiers
import PhotosUI

struct VideoInputsView: View {
    @ObservedObject var store: WorkspaceStore
    @State private var importing = false
    @State private var endImage = false
    @State private var endPhoto: PhotosPickerItem?
    @State private var keyframePhoto: PhotosPickerItem?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Camera motion")
                Spacer()
                Picker("Camera motion", selection: Binding(get: { store.draft.cameraMotion ?? "none" }, set: { store.draft.cameraMotion = $0 })) {
                    ForEach(["none", "dolly_in", "dolly_out", "dolly_left", "dolly_right", "jib_up", "jib_down", "static", "focus_shift"], id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0) }
                }
                .labelsHidden()
                .accessibilityIdentifier("video-camera-motion")
            }
            Toggle("Generate audio", isOn: Binding(get: { store.draft.generateAudio ?? true }, set: { store.draft.generateAudio = $0 }))
            if (store.draft.videoFrames ?? []).isEmpty {
                Button(store.draft.endImageID == nil ? "Choose end image…" : "Replace end image…") { endImage = true; importing = true }.disabled(store.reference == nil)
                PhotosPicker("End image from Photos", selection: $endPhoto, matching: .images).disabled(store.reference == nil)
                if let id = store.draft.endImageID {
                    if let image = UIImage(contentsOfFile: store.videoImageURL(id).path) { Image(uiImage: image).resizable().scaledToFit().frame(height: 80).accessibilityLabel("End image") }
                    Button("Remove end image") { store.draft.endImageID = nil }
                }
            }
            ForEach(store.draft.videoFrames ?? []) { frame in
                if let index = store.draft.videoFrames?.firstIndex(where: { $0.id == frame.id }) {
                    VStack {
                        if let image = UIImage(contentsOfFile: store.videoImageURL(frame.id).path) { Image(uiImage: image).resizable().scaledToFit().frame(height: 60) }
                        Stepper("Frame \(frame.frameIndex)", value: Binding(get: { store.draft.videoFrames?[index].frameIndex ?? 0 }, set: { store.draft.videoFrames?[index].frameIndex = $0 }), in: 0...max(0, store.draft.frames - 1))
                        Text("Strength \(frame.strength, format: .percent.precision(.fractionLength(0)))").font(.caption)
                        Slider(value: Binding(get: { store.draft.videoFrames?[index].strength ?? 1 }, set: { store.draft.videoFrames?[index].strength = $0 }), in: 0...1).accessibilityLabel("Keyframe strength")
                        Button("Remove keyframe") { store.draft.videoFrames?.removeAll { $0.id == frame.id } }
                    }
                }
            }
            Button("Add timed keyframe…") { endImage = false; importing = true }
                .disabled(store.reference != nil || store.draft.endImageID != nil || (store.draft.videoFrames?.count ?? 0) >= 10)
            PhotosPicker("Keyframe from Photos", selection: $keyframePhoto, matching: .images)
                .disabled(store.reference != nil || store.draft.endImageID != nil || (store.draft.videoFrames?.count ?? 0) >= 10)
            Text("Use start/end images or up to ten timed keyframes. Keyframes anchor the timeline; they are not separate subject/style references.").font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: endPhoto) { _, item in
            Task { do { if let data = try await item?.loadTransferable(type: Data.self) { try add(data, isEnd: true) } } catch { store.error = error.localizedDescription }; endPhoto = nil }
        }
        .onChange(of: keyframePhoto) { _, item in
            Task { do { if let data = try await item?.loadTransferable(type: Data.self) { try add(data, isEnd: false) } } catch { store.error = error.localizedDescription }; keyframePhoto = nil }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            do {
                let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                try add(Data(contentsOf: url), isEnd: endImage)
            } catch { store.error = error.localizedDescription }
        }
    }
    private func add(_ data: Data, isEnd: Bool) throws {
        let previous = store.reference
        defer { store.reference = previous }
        try store.setReference(data)
        guard let png = store.reference else { return }
        if isEnd {
            let id = UUID(); try store.files.write(png, to: store.videoImageURL(id)); store.draft.endImageID = id
        }
        else {
            var frames = store.draft.videoFrames ?? []
            guard frames.count < 10 else { return }
            let occupied = Set(frames.map(\.frameIndex))
            let preferred = min(store.draft.frames - 1, frames.count * 24)
            let position = occupied.contains(preferred) ? ((0..<store.draft.frames).first { !occupied.contains($0) } ?? 0) : preferred
            let frame = DraftVideoFrame(frameIndex: position)
            try store.files.write(png, to: store.videoImageURL(frame.id))
            frames.append(frame)
            store.draft.videoFrames = frames
        }
    }

}
