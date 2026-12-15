import SwiftUI
import AppKit

/// Semantic design tokens. Views never use raw hex values — only these.
/// Neutrals are tuned between Claude Desktop's warm charcoal and the cool
/// indigo of the cmux theme (#2F3145 panes, #C79BEA accent).
enum Theme {
    enum Palette {
        static let windowBackground = Color(hex: 0x1A1A1E)
        static let composerBackground = Color(hex: 0x25252A)
        static let elevated = Color(hex: 0x2C2D33)
        static let popoverBackground = Color(hex: 0x27282D)
        static let hover = Color(hex: 0x303139)
        static let selection = Color(hex: 0x36373F)
        /// Highlight for rows drawn on the native (vibrant) popover material.
        static let rowHighlight = Color.white.opacity(0.08)

        static let textPrimary = Color(hex: 0xECECF0)
        static let textSecondary = Color(hex: 0xA1A1AA)
        static let textMuted = Color(hex: 0x73737D)
        static let textPlaceholder = Color(hex: 0x6B6B75)

        static let border = Color(hex: 0x383940)
        static let borderStrong = Color(hex: 0x46474F)
        static let divider = Color(hex: 0x313238)

        static let success = Color(hex: 0xA6DA95)
        static let warning = Color(hex: 0xE5C890)
        static let error = Color(hex: 0xED8796)

        static let claudeAccent = Color(hex: 0xD97757)
        static let claudeWorkAccent = Color(hex: 0xCBA6F7)
        static let codexAccent = Color(hex: 0xE5E7EB)

        static let nsWindowBackground = NSColor(hex: 0x1A1A1E)
    }

    /// 4-point spacing scale.
    enum Space {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    enum Radius {
        static let composer: CGFloat = 16
        static let popover: CGFloat = 12
        static let control: CGFloat = 8
        static let row: CGFloat = 8
        static let send: CGFloat = 10
    }

    enum Typeface {
        /// Editorial serif heading (New York), echoing Claude Desktop's welcome title.
        static let welcome = Font.system(size: 32, weight: .regular, design: .serif)
        static let prompt = NSFont.systemFont(ofSize: 15, weight: .regular)
        static let body = Font.system(size: 14, weight: .regular)
        static let bodyMedium = Font.system(size: 14, weight: .medium)
        static let control = Font.system(size: 13, weight: .regular)
        static let controlMedium = Font.system(size: 13, weight: .medium)
        static let secondary = Font.system(size: 12, weight: .regular)
        static let caption = Font.system(size: 11, weight: .regular)
        static let sectionLabel = Font.system(size: 11.5, weight: .medium)
        static let path = Font.system(size: 11.5, weight: .regular, design: .monospaced)
    }

    enum Motion {
        static let quick = Animation.easeOut(duration: 0.12)
        static let standard = Animation.easeInOut(duration: 0.18)
    }

    static let contentWidth: CGFloat = 680
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

/// Animation helper that honours the system Reduce Motion setting.
struct MotionAware: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: AnyHashable
    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    func motion<V: Hashable>(_ animation: Animation = Theme.Motion.standard, value: V) -> some View {
        modifier(MotionAware(animation: animation, value: AnyHashable(value)))
    }
}

func withMotion(_ animation: Animation = Theme.Motion.standard, _ body: () -> Void) {
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        body()
    } else {
        withAnimation(animation, body)
    }
}
