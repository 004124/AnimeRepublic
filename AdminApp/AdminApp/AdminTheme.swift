import SwiftUI

enum AdminTheme {
    static let accent = Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0)
    static let accent2 = Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0)
    static let bg = Color(red: 7.0 / 255.0, green: 12.0 / 255.0, blue: 10.0 / 255.0)
    static let panel = Color(red: 16.0 / 255.0, green: 24.0 / 255.0, blue: 19.0 / 255.0)
    static let panel2 = Color(red: 11.0 / 255.0, green: 18.0 / 255.0, blue: 14.0 / 255.0)
    static let field = Color(red: 10.0 / 255.0, green: 17.0 / 255.0, blue: 13.0 / 255.0)
    static let line = Color.white.opacity(0.09)
    static let text = Color(red: 233.0 / 255.0, green: 245.0 / 255.0, blue: 238.0 / 255.0)
    static let muted = Color(red: 136.0 / 255.0, green: 163.0 / 255.0, blue: 150.0 / 255.0)
    static let danger = Color(red: 239.0 / 255.0, green: 83.0 / 255.0, blue: 80.0 / 255.0)
    static let warn = Color(red: 255.0 / 255.0, green: 183.0 / 255.0, blue: 77.0 / 255.0)

    static var background: some View {
        ZStack {
            bg
            RadialGradient(colors: [accent.opacity(0.16), .clear],
                           center: UnitPoint(x: 0.1, y: -0.1),
                           startRadius: 10, endRadius: 520)
            RadialGradient(colors: [accent2.opacity(0.08), .clear],
                           center: UnitPoint(x: 1.1, y: 0.1),
                           startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

struct AdminCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var corner: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                LinearGradient(colors: [Color.white.opacity(0.035), Color.white.opacity(0.01)],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: corner, style: .continuous)
            )
            .background(AdminTheme.panel, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(AdminTheme.line, lineWidth: 1)
            )
    }
}

extension View {
    func adminCard(padding: CGFloat = 16, corner: CGFloat = 20) -> some View {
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
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.16), in: Capsule())
    }
    private var color: Color {
        switch style {
        case .normal: return AdminTheme.accent2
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
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(filled ? Color.white : AdminTheme.text)
            .frame(height: 42)
            .padding(.horizontal, 18)
            .background(filled ? color : Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct AdminSmallButtonStyle: ButtonStyle {
    var color: Color = Color.white.opacity(0.1)
    var textColor: Color = AdminTheme.text
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(textColor)
            .frame(height: 34)
            .padding(.horizontal, 13)
            .background(color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct AdminTextFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 15))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
            )
    }
}

extension View {
    func adminField() -> some View { modifier(AdminTextFieldStyle()) }
}
