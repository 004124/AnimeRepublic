import SwiftUI

/// macOS 风格深色管理端主题
enum AdminTheme {
    static let accent = Color(red: 10.0 / 255.0, green: 132.0 / 255.0, blue: 255.0 / 255.0)      // macOS 系统蓝
    static let accent2 = Color(red: 100.0 / 255.0, green: 210.0 / 255.0, blue: 255.0 / 255.0)   // 链接 / 高亮
    static let success = Color(red: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0)     // macOS 系统绿
    static let bg = Color(red: 24.0 / 255.0, green: 24.0 / 255.0, blue: 27.0 / 255.0)
    static let panel = Color(red: 38.0 / 255.0, green: 38.0 / 255.0, blue: 42.0 / 255.0)
    static let panel2 = Color(red: 30.0 / 255.0, green: 30.0 / 255.0, blue: 33.0 / 255.0)
    static let field = Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 31.0 / 255.0)
    static let line = Color.white.opacity(0.09)
    static let text = Color(red: 245.0 / 255.0, green: 245.0 / 255.0, blue: 247.0 / 255.0)
    static let muted = Color(red: 152.0 / 255.0, green: 152.0 / 255.0, blue: 157.0 / 255.0)
    static let danger = Color(red: 255.0 / 255.0, green: 69.0 / 255.0, blue: 58.0 / 255.0)
    static let warn = Color(red: 255.0 / 255.0, green: 159.0 / 255.0, blue: 10.0 / 255.0)

    static var background: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 32.0 / 255.0, green: 32.0 / 255.0, blue: 36.0 / 255.0),
                Color(red: 20.0 / 255.0, green: 20.0 / 255.0, blue: 23.0 / 255.0)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(red: 0.06, green: 0.28, blue: 0.52).opacity(0.24), .clear],
                           center: UnitPoint(x: 0.08, y: 0.0),
                           startRadius: 8, endRadius: 560)
            RadialGradient(colors: [Color(red: 0.34, green: 0.18, blue: 0.50).opacity(0.16), .clear],
                           center: UnitPoint(x: 1.0, y: 1.0),
                           startRadius: 8, endRadius: 520)
            Color.black.opacity(0.10)
        }
        .ignoresSafeArea()
    }
}

struct AdminCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var corner: CGFloat = 12
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                LinearGradient(colors: [Color.white.opacity(0.045), Color.white.opacity(0.012)],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: corner, style: .continuous)
            )
            .background(AdminTheme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.22), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func adminCard(padding: CGFloat = 16, corner: CGFloat = 12) -> some View {
        modifier(AdminCardModifier(padding: padding, corner: corner))
    }
}

struct AdminBadge: View {
    let text: String
    var style: Style = .normal
    enum Style { case normal, off, warn, danger }
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(color.opacity(0.17), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(color.opacity(0.18), lineWidth: 0.6)
            )
    }
    private var color: Color {
        switch style {
        case .normal: return AdminTheme.success
        case .off: return AdminTheme.muted
        case .warn: return AdminTheme.warn
        case .danger: return AdminTheme.danger
        }
    }
}

struct AdminPrimaryButtonStyle: ButtonStyle {
    var color: Color = AdminTheme.accent
    var filled: Bool = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(filled ? Color.white : AdminTheme.text)
            .frame(height: 36)
            .padding(.horizontal, 16)
            .background(
                filled ? color : Color.white.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(filled ? 0.12 : 0.08), lineWidth: 0.6)
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct AdminSmallButtonStyle: ButtonStyle {
    var color: Color = Color.white.opacity(0.08)
    var textColor: Color = AdminTheme.text
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(textColor)
            .frame(height: 30)
            .padding(.horizontal, 11)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct AdminTextFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 14))
            .foregroundStyle(AdminTheme.text)
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
            )
    }
}

extension View {
    func adminField() -> some View { modifier(AdminTextFieldStyle()) }
}
