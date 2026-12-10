import SwiftUI

enum StudioTheme {
    static let background = Color(red: 0.125, green: 0.145, blue: 0.17)
    static let surface = Color(red: 0.15, green: 0.18, blue: 0.21)
    static let raised = Color(red: 0.19, green: 0.22, blue: 0.25)
    static let yellow = Color(red: 1, green: 0.99, blue: 0.46)
    static let ink = Color(red: 0.94, green: 0.95, blue: 0.96)
    static let muted = Color(red: 0.69, green: 0.73, blue: 0.77)
    static let line = Color.white.opacity(0.1)
    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let face = weight == .bold ? "Bold" : weight == .semibold ? "SemiBold" : weight == .medium ? "Medium" : "Regular"
        return .custom("Poppins-\(face)", size: size, relativeTo: size >= 24 ? .title2 : .body)
    }
}

struct StudioAction: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(StudioTheme.font(15, weight: .semibold))
            .frame(minHeight: 48).frame(maxWidth: .infinity)
            .foregroundStyle(primary ? StudioTheme.background : StudioTheme.ink)
            .background(primary ? StudioTheme.yellow : StudioTheme.raised, in: RoundedRectangle(cornerRadius: 15))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
    }
}

struct StudioCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(StudioTheme.line))
    }
}

struct SectionCaption: View {
    let title: String
    var body: some View {
        Text(title.uppercased()).font(StudioTheme.font(10, weight: .semibold)).tracking(1.8).foregroundStyle(StudioTheme.muted)
    }
}

struct EmptyWorkspace: View {
    let symbol: String
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 30, weight: .light)).foregroundStyle(StudioTheme.yellow).padding(.bottom, 5)
            Text(title).font(StudioTheme.font(20, weight: .semibold)).multilineTextAlignment(.center)
            Text(detail).font(StudioTheme.font(13)).foregroundStyle(StudioTheme.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }.padding(30).frame(maxWidth: .infinity)
    }
}

struct Pill: View {
    let text: String
    var symbol: String? = nil
    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            Text(text).lineLimit(1)
        }.font(StudioTheme.font(11, weight: .medium)).foregroundStyle(StudioTheme.muted)
            .padding(.horizontal, 10).padding(.vertical, 7).background(StudioTheme.raised, in: Capsule())
    }
}
