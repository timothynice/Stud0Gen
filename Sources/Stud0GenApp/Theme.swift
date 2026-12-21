import SwiftUI
import CoreText

// Canonical HSL values from Timothy Nice's Studi0-design.md.
enum Studi0Theme {
    static let background = hsl(210, 15, 15)
    static let card = hsl(214, 19, 18)
    static let sidebar = hsl(210, 14, 12)
    static let primary = hsl(215, 20, 45)
    static let brand = hsl(58, 100, 73)
    static let secondary = hsl(210, 12, 22)
    static func hsl(_ hue: Double, _ saturation: Double, _ lightness: Double) -> Color {
        let s = saturation / 100, l = lightness / 100
        let v = l + s * min(l, 1-l)
        return Color(hue: hue / 360, saturation: v == 0 ? 0 : 2 * (1 - l / v), brightness: v)
    }
    static func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let face = weight == .bold ? "Bold" : weight == .semibold ? "SemiBold" : weight == .medium ? "Medium" : "Regular"
        return .custom("Poppins-\(face)", size: size)
    }
    static func registerFonts() {
        guard let folder = (ProcessInfo.processInfo.environment["STUD0GEN_RESOURCES"].map { URL(fileURLWithPath: $0) } ?? Bundle.main.resourceURL)?.appendingPathComponent("Fonts"), let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension == "ttf" { CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil) }
    }
}

/// Shared hover feedback for buttons and links, including borderless actions.
struct Studi0ButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        HoverBody(configuration: configuration, prominent: prominent)
    }
    private struct HoverBody: View {
        let configuration: ButtonStyle.Configuration
        let prominent: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false
        var body: some View {
            configuration.label
                .padding(.horizontal, 6).padding(.vertical, 4)
                .background(Studi0Theme.brand.opacity(enabled && (hovering || configuration.isPressed) ? (configuration.isPressed ? 0.22 : 0.12) : 0))
                .background(prominent ? Studi0Theme.primary : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Studi0Theme.brand.opacity(enabled && hovering ? 0.5 : 0)))
                .opacity(enabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 6))
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.12), value: hovering)
        }
    }
}
