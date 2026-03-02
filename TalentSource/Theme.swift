// Theme.swift
// TalentSource
// Adaptive Design System — supports Dark & Light mode

import SwiftUI

// MARK: - Color Palette
struct TSTheme {

    // MARK: Adaptive Colors (respond to system / preferredColorScheme automatically)
    static let background       = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "0D0D0D") : UIColor(hex: "F2F2F7")
    }))
    static let surfacePrimary   = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "1A1A1A") : UIColor(hex: "FFFFFF")
    }))
    static let surfaceSecondary = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "242424") : UIColor(hex: "F2F2F7")
    }))
    static let surfaceTertiary  = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "2E2E2E") : UIColor(hex: "E5E5EA")
    }))

    static let textPrimary      = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "F5F5F5") : UIColor(hex: "1C1C1E")
    }))
    static let textSecondary    = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "A0A0A0") : UIColor(hex: "6C6C70")
    }))
    static let textTertiary     = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "6B6B6B") : UIColor(hex: "AEAEB2")
    }))
    static let border           = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "333333") : UIColor(hex: "D1D1D6")
    }))
    static let divider          = Color(UIColor(dynamicProvider: { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: "2A2A2A") : UIColor(hex: "E5E5EA")
    }))

    // MARK: Accent (same in both modes)
    static let accent           = Color(hex: "E85D04")
    static let accentSecondary  = Color(hex: "F48C06")
    static let accentGlow       = Color(hex: "E85D04").opacity(0.45)

    // MARK: Status
    static let success          = Color(hex: "06D6A0")
    static let warning          = Color(hex: "FFD166")
    static let danger           = Color(hex: "EF476F")
    static let info             = Color(hex: "118AB2")

    // MARK: Fame Tiers
    static let tierUndiscovered = Color(hex: "6B6B6B")
    static let tierRising       = Color(hex: "118AB2")
    static let tierEstablished  = Color(hex: "06D6A0")
    static let tierStar         = Color(hex: "F48C06")
    static let tierMegastar     = Color(hex: "E85D04")
    static let tierIcon         = Color(hex: "FFD166")

    // MARK: Gradients
    static let cardGradient = LinearGradient(
        colors: [surfacePrimary, surfaceSecondary],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let accentGradient = LinearGradient(
        colors: [accent, accentSecondary],
        startPoint: .leading, endPoint: .trailing
    )
    static let heroGradient = LinearGradient(
        colors: [Color.clear, background.opacity(0.8), background],
        startPoint: .top, endPoint: .bottom
    )
    static let strongBottomScrim = LinearGradient(
        stops: [
            .init(color: .clear,               location: 0.22),
            .init(color: .black.opacity(0.25),  location: 0.45),
            .init(color: .black.opacity(0.65),  location: 0.68),
            .init(color: .black.opacity(0.92),  location: 1.0)
        ],
        startPoint: .top, endPoint: .bottom
    )

    // MARK: Typography
    struct Font {
        static let display     = SwiftUI.Font.system(size: 27, weight: .semibold, design: .rounded)
        static let largeTitle  = SwiftUI.Font.system(size: 34, weight: .bold)
        static let title       = SwiftUI.Font.system(size: 24, weight: .bold)
        static let title2      = SwiftUI.Font.system(size: 20, weight: .semibold)
        static let headline    = SwiftUI.Font.system(size: 17, weight: .semibold)
        static let body        = SwiftUI.Font.system(size: 15, weight: .regular)
        static let callout     = SwiftUI.Font.system(size: 14, weight: .medium)
        static let caption     = SwiftUI.Font.system(size: 12, weight: .regular)
        static let captionBold = SwiftUI.Font.system(size: 12, weight: .semibold)
        static let micro       = SwiftUI.Font.system(size: 10, weight: .medium)
        static let mono        = SwiftUI.Font.system(size: 13, weight: .regular, design: .monospaced)
    }

    // MARK: Spacing
    struct Spacing {
        static let xs: CGFloat   = 4
        static let sm: CGFloat   = 8
        static let md: CGFloat   = 12
        static let lg: CGFloat   = 16
        static let xl: CGFloat   = 24
        static let xxl: CGFloat  = 32
        static let xxxl: CGFloat = 48
    }

    // MARK: Corner Radius
    struct Radius {
        static let sm: CGFloat   = 6
        static let md: CGFloat   = 10
        static let lg: CGFloat   = 14
        static let xl: CGFloat   = 20
        static let full: CGFloat = 100
    }

    // MARK: Animation Constants
    struct Animation {
        static let pressScale: CGFloat = 0.97
        static let pressDuration: Double = 0.12
        static let press: SwiftUI.Animation = .easeInOut(duration: 0.12)
        static let spring: SwiftUI.Animation = .spring(response: 0.28, dampingFraction: 0.5)
    }

    // MARK: Component Sizes
    struct Size {
        static let starButton: CGFloat  = 60
        static let avatarSmall: CGFloat = 33
        static let ctaVerticalPad: CGFloat = 18
        static let ctaRadius: CGFloat   = 22
    }
}

// MARK: - UIColor Hex Init (for adaptive colors)
extension UIColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:  (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:  (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:  (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default: (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(red: CGFloat(r)/255, green: CGFloat(g)/255, blue: CGFloat(b)/255, alpha: CGFloat(a)/255)
    }
}

// MARK: - Color Hex Init (for static accent/status colors)
extension Color {
    init(hex: String) {
        self.init(UIColor(hex: hex))
    }
}

// MARK: - Button Styles
struct GlowButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.vertical, TSTheme.Size.ctaVerticalPad)
            .background(
                isEnabled
                    ? TSTheme.accentGradient
                    : LinearGradient(colors: [Color.gray.opacity(0.3), Color.gray.opacity(0.3)],
                                     startPoint: .leading, endPoint: .trailing)
            )
            .overlay(
                LinearGradient(
                    colors: [Color.white.opacity(0.18), Color.white.opacity(0)],
                    startPoint: .top, endPoint: .center
                )
                .allowsHitTesting(false)
            )
            .foregroundColor(isEnabled ? .white : Color.white.opacity(0.4))
            .font(TSTheme.Font.headline)
            .cornerRadius(TSTheme.Size.ctaRadius)
            .shadow(color: isEnabled ? TSTheme.accentGlow : .clear, radius: configuration.isPressed ? 4 : 8, y: 6)
            .scaleEffect(configuration.isPressed ? TSTheme.Animation.pressScale : 1.0)
            .animation(TSTheme.Animation.press, value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.2), value: isEnabled)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.vertical, TSTheme.Spacing.md)
            .background(TSTheme.surfaceSecondary)
            .foregroundColor(TSTheme.textPrimary)
            .font(TSTheme.Font.headline)
            .cornerRadius(TSTheme.Radius.md)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                .stroke(TSTheme.border, lineWidth: 0.5))
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct TalentSourceCardStyle: ViewModifier {
    var isSelected: Bool = false
    func body(content: Content) -> some View {
        content
            .background(TSTheme.surfacePrimary)
            .cornerRadius(TSTheme.Radius.lg)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                .stroke(isSelected ? TSTheme.accent : TSTheme.border,
                        lineWidth: isSelected ? 1.5 : 0.5))
            .shadow(color: Color(UIColor { t in
                t.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.3) : UIColor.black.withAlphaComponent(0.08)
            }), radius: 8, x: 0, y: 4)
    }
}

// MARK: - View Extensions
extension View {
    func castHubCard(isSelected: Bool = false) -> some View {
        modifier(TalentSourceCardStyle(isSelected: isSelected))
    }
    func sectionHeader() -> some View {
        self.font(TSTheme.Font.caption)
            .foregroundColor(TSTheme.textTertiary)
            .textCase(.uppercase)
            .tracking(1.2)
    }
    @ViewBuilder
    func `if`<Transform: View>(_ condition: Bool, transform: (Self) -> Transform) -> some View {
        if condition { transform(self) } else { self }
    }

    func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }

    func pulseAnimation(duration: Double = 1.6) -> some View {
        self
            .modifier(PulseModifier(duration: duration))
    }

    func avatarGlowRing(color: Color) -> some View {
        self
            .overlay(Circle().stroke(color.opacity(0.6), lineWidth: 1.5))
            .shadow(color: color.opacity(0.45), radius: 6)
    }
}

// MARK: - Pulse Modifier
struct PulseModifier: ViewModifier {
    let duration: Double
    @State private var isPulsing = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPulsing ? 1.06 : 1.0)
            .opacity(isPulsing ? 0.85 : 1.0)
            .animation(.easeInOut(duration: duration).repeatForever(autoreverses: true), value: isPulsing)
            .onAppear { isPulsing = true }
    }
}

// MARK: - Danger Button Style (withdraw / delete actions)
struct DangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TSTheme.Font.headline)
            .foregroundColor(TSTheme.danger)
            .frame(maxWidth: .infinity)
            .padding(.vertical, TSTheme.Spacing.md)
            .background(TSTheme.danger.opacity(configuration.isPressed ? 0.2 : 0.1))
            .cornerRadius(TSTheme.Radius.lg)
            .overlay(
                RoundedRectangle(cornerRadius: TSTheme.Radius.lg)
                    .stroke(TSTheme.danger.opacity(0.4), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Ghost Button Style
struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, TSTheme.Spacing.xl)
            .padding(.vertical, TSTheme.Spacing.md)
            .background(.ultraThinMaterial)
            .foregroundColor(.white)
            .font(TSTheme.Font.headline)
            .cornerRadius(TSTheme.Size.ctaRadius)
            .overlay(
                RoundedRectangle(cornerRadius: TSTheme.Size.ctaRadius)
                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? TSTheme.Animation.pressScale : 1.0)
            .animation(TSTheme.Animation.press, value: configuration.isPressed)
    }
}

// MARK: - Scale Press Style
struct ScalePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(TSTheme.Animation.press, value: configuration.isPressed)
    }
}

// MARK: - View Profile Button Style
struct ViewProfileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, TSTheme.Size.ctaVerticalPad)
            .background(
                ZStack {
                    TSTheme.accentGradient
                    LinearGradient(
                        colors: [Color.white.opacity(0.18), Color.white.opacity(0)],
                        startPoint: .top, endPoint: .center
                    )
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: TSTheme.Size.ctaRadius, style: .continuous))
            .shadow(color: TSTheme.accentGlow.opacity(0.18), radius: 20, y: 6)
            .scaleEffect(configuration.isPressed ? TSTheme.Animation.pressScale : 1.0)
            .animation(TSTheme.Animation.press, value: configuration.isPressed)
    }
}

// MARK: - URL Safety Extension
// Prevents AsyncImage receiving file://, local://, or malformed schemes.
extension URL {
    /// True for http, https, and file (dev) — all safe for AsyncImage.
    var isSafe: Bool {
        guard let s = scheme else { return false }
        return s == "https" || s == "http" || s == "file"
    }
}
