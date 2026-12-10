import SwiftUI

/// Aspect thumbnails share a fixed bounding box so portrait and landscape compare honestly.
struct CanvasThumbnail: View {
    let canvas: String
    private var size: CGSize {
        let values = canvas.components(separatedBy: CharacterSet(charactersIn: "×xX")).compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard values.count == 2, values.allSatisfy({ $0 > 0 && $0.isFinite }) else { return CGSize(width: 1, height: 1) }
        return CGSize(width: values[0], height: values[1])
    }
    var ratioLabel: String {
        let w = Int(size.width), h = Int(size.height)
        var a = w, b = h
        while b != 0 { (a, b) = (b, a % b) }
        return "\(w / max(1, a)):\(h / max(1, a))"
    }
    var body: some View {
        let scale = 32 / max(size.width, size.height)
        RoundedRectangle(cornerRadius: 3)
            .fill(Studi0Theme.brand.opacity(0.15))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Studi0Theme.brand.opacity(0.8)))
            .frame(width: size.width * scale, height: size.height * scale)
            .frame(width: 40, height: 36).accessibilityHidden(true)
    }
}

struct CanvasDropdown: View {
    @Binding var selection: String
    let presets: [String]
    @State private var expanded = false
    @FocusState private var focused: String?
    private var choices: [String] { presets.contains(selection) ? presets : presets + [selection] }
    var body: some View {
        HStack {
            Text("Canvas")
            Spacer()
            Button { expanded.toggle() } label: {
                HStack(spacing: 8) {
                    CanvasThumbnail(canvas: selection)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selection).monospacedDigit()
                        Text(CanvasThumbnail(canvas: selection).ratioLabel).font(.caption).foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                }.padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Studi0Theme.secondary.opacity(0.7)).clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Studi0Theme.brand.opacity(expanded ? 0.5 : 0.16)))
            }.buttonStyle(Studi0ButtonStyle()).accessibilityLabel("Canvas")
                .accessibilityValue(selection).accessibilityIdentifier("canvasDropdown")
                .popover(isPresented: $expanded, arrowEdge: .trailing) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CANVAS").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
                        ScrollView {
                            VStack(spacing: 4) {
                                ForEach(choices, id: \.self) { canvas in
                                    Button { selection = canvas; expanded = false } label: {
                                        HStack(spacing: 10) {
                                            CanvasThumbnail(canvas: canvas)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(canvas).font(Studi0Theme.font(size: 12, weight: .medium)).monospacedDigit()
                                                Text(CanvasThumbnail(canvas: canvas).ratioLabel + (presets.contains(canvas) ? "" : " · reused"))
                                                    .font(Studi0Theme.font(size: 10)).foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: "checkmark").foregroundStyle(Studi0Theme.brand).opacity(selection == canvas ? 1 : 0)
                                        }.padding(7).contentShape(Rectangle())
                                            .background(Studi0Theme.brand.opacity(selection == canvas ? 0.08 : 0)).clipShape(RoundedRectangle(cornerRadius: 7))
                                    }.buttonStyle(Studi0ButtonStyle()).focused($focused, equals: canvas)
                                        .accessibilityLabel("\(canvas), \(CanvasThumbnail(canvas: canvas).ratioLabel)")
                                }
                            }.background(OverlayScrollTreatment())
                        }.frame(maxHeight: 350)
                        Divider()
                        Text("Larger canvases need more memory and usually take longer.").font(.caption).foregroundStyle(.secondary)
                    }.padding(14).frame(width: 280).background(Studi0Theme.card).preferredColorScheme(.dark)
                        .onAppear { focused = selection }
                        .onExitCommand { expanded = false }
                        .onMoveCommand { direction in
                            guard direction == .up || direction == .down, let i = choices.firstIndex(of: focused ?? selection) else { return }
                            let next = i + (direction == .down ? 1 : -1)
                            if choices.indices.contains(next) { focused = choices[next] }
                        }
                }
        }
    }
}
