import SwiftUI
import AppKit
import UniformTypeIdentifiers
import H3Core

struct VideoInputsView: View {
    @ObservedObject var studio: Studio
    private func choose(_ action: (String) -> Void) {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.image]; panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { action(url.path) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Camera motion", selection: Binding(get: { studio.videoInputs.cameraMotion ?? "none" }, set: { studio.videoInputs.cameraMotion = $0 })) {
                ForEach(VideoInputs.cameraMotions, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0) }
            }
            Toggle("Generate audio", isOn: $studio.videoInputs.audio)
            if studio.videoInputs.keyframes.isEmpty {
                HStack {
                    Button("End image…") { choose { studio.videoInputs.endImage = $0 } }
                        .disabled(studio.inputImage.isEmpty)
                    if let end = studio.videoInputs.endImage {
                        Text(URL(fileURLWithPath: end).lastPathComponent).lineLimit(1)
                        Button("Remove") { studio.videoInputs.endImage = nil }
                    }
                }
            }
            Text("Timed keyframes anchor images at specific frames. Use up to ten, instead of start/end images.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(studio.videoInputs.keyframes.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 6) {
                    Text(URL(fileURLWithPath: studio.videoInputs.keyframes[index].imagePath).lastPathComponent).lineLimit(1)
                    Stepper("Frame \(studio.videoInputs.keyframes[index].frameIndex)", value: $studio.videoInputs.keyframes[index].frameIndex, in: 0...max(0, studio.frames - 1))
                    Slider(value: $studio.videoInputs.keyframes[index].strength, in: 0...1).help("Image strength")
                    Button("Remove") { studio.videoInputs.keyframes.remove(at: index) }
                }
            }
            Button("Add timed keyframe…") {
                choose { path in
                    let occupied = Set(studio.videoInputs.keyframes.map(\.frameIndex))
                    let preferred = min(studio.frames - 1, studio.videoInputs.keyframes.count * 24)
                    let position = occupied.contains(preferred) ? ((0..<studio.frames).first { !occupied.contains($0) } ?? 0) : preferred
                    studio.videoInputs.keyframes.append(VideoKeyframe(imagePath: path, frameIndex: position))
                }
            }.disabled(studio.videoInputs.keyframes.count >= 10 || !studio.inputImage.isEmpty || studio.videoInputs.endImage != nil)
        }.font(.caption)
    }
}
