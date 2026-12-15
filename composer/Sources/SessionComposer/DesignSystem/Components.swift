import SwiftUI

/// Compact toolbar control: quiet by default, gentle fill on hover/press.
struct ChipButtonStyle: ButtonStyle {
    var isActive = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typeface.control)
            .foregroundStyle(hovering || isActive ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .fill(isActive ? Theme.Palette.selection : (hovering ? Theme.Palette.hover : .clear))
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .onHover { hovering = $0 }
            .motion(Theme.Motion.quick, value: hovering)
            .motion(Theme.Motion.quick, value: configuration.isPressed)
    }
}

/// Small borderless icon button (refresh, favourite, remove…).
struct IconButtonStyle: ButtonStyle {
    var tint: Color = Theme.Palette.textMuted
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(hovering ? Theme.Palette.textPrimary : tint)
            .frame(width: 24, height: 24)
            .background(Circle().fill(hovering ? Theme.Palette.hover : .clear))
            .contentShape(Circle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onHover { hovering = $0 }
            .motion(Theme.Motion.quick, value: hovering)
    }
}

/// Subtle text button ("Browse…", "Show all").
struct QuietButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typeface.secondary)
            .foregroundStyle(hovering ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(hovering ? Theme.Palette.hover : .clear))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onHover { hovering = $0 }
            .motion(Theme.Motion.quick, value: hovering)
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.Typeface.sectionLabel)
            .foregroundStyle(Theme.Palette.textMuted)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct KeyHint: View {
    let keys: String
    let label: String
    var body: some View {
        HStack(spacing: 5) {
            Text(keys)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.Palette.textSecondary)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 17)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Theme.Palette.border, lineWidth: 1))
            Text(label)
                .font(Theme.Typeface.caption)
                .foregroundStyle(Theme.Palette.textMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small rounded tile holding a brand glyph.
struct AgentTile: View {
    let agent: AgentID
    var size: CGFloat = 26
    var body: some View {
        BrandGlyph(mark: agent.mark, color: agent.accent, size: size * 0.6)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(agent.accent.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(agent.accent.opacity(0.22), lineWidth: 0.75))
    }
}

/// Row used inside picker popovers.
struct PickerRowView<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var tag: String? = nil
    var tagColor: Color = Theme.Palette.textSecondary
    var isSelected = false
    var isHighlighted = false
    var isEnabled = true
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 10) {
            leading()
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(Theme.Typeface.control)
                        .foregroundStyle(isEnabled ? Theme.Palette.textPrimary : Theme.Palette.textMuted)
                        .lineLimit(1)
                    if let tag {
                        Text(tag)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(tagColor)
                            .fixedSize()
                    }
                }
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.textMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(subtitle)
                }
            }
            Spacer(minLength: 8)
            trailing()
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .opacity(isSelected ? 1 : 0)
                .frame(width: 14)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, subtitle == nil ? 7 : 6)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
            .fill(isHighlighted ? Theme.Palette.rowHighlight : .clear))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

extension PickerRowView where Leading == EmptyView {
    init(title: String, subtitle: String? = nil, tag: String? = nil, tagColor: Color = Theme.Palette.textSecondary,
         isSelected: Bool = false, isHighlighted: Bool = false,
         isEnabled: Bool = true, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(title: title, subtitle: subtitle, tag: tag, tagColor: tagColor, isSelected: isSelected,
                  isHighlighted: isHighlighted, isEnabled: isEnabled, leading: { EmptyView() }, trailing: trailing)
    }
}

/// Tiny 4-bar meter used for effort levels instead of mixed pictograms.
struct EffortMeter: View {
    /// 0 = default (no bars filled), 1…5 filled bars.
    let level: Int
    var tint: Color = Theme.Palette.textSecondary
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<5, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(i < level ? tint : Theme.Palette.borderStrong)
                    .frame(width: 2.5, height: 4 + CGFloat(i) * 2.5)
            }
        }
        .frame(width: 20, height: 16, alignment: .bottom)
        .accessibilityHidden(true)
    }

    static func level(for id: String?) -> Int {
        switch id {
        case nil: return 0
        case "minimal": return 1
        case "low": return 1
        case "medium": return 2
        case "high": return 3
        case "xhigh": return 4
        default: return 5
        }
    }
}

struct Divider1: View {
    var body: some View {
        Rectangle().fill(Theme.Palette.divider).frame(height: 1).padding(.vertical, 4).padding(.horizontal, 6)
    }
}

/// Container for every dropdown panel: solid elevated surface, hairline
/// border and soft shadow. Scrolls only when the content doesn't fit.
struct PopoverSurface<Content: View>: View {
    var width: CGFloat = 300
    @ViewBuilder var content: () -> Content

    private var stack: some View {
        VStack(alignment: .leading, spacing: 0, content: content).padding(6)
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            stack
            ScrollView(.vertical) { stack }.scrollIndicators(.automatic)
        }
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.popover, style: .continuous)
            .fill(Theme.Palette.popoverBackground))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.popover, style: .continuous)
            .strokeBorder(Theme.Palette.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.popover, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
        .environment(\.colorScheme, .dark)
    }
}

/// Anchors used to position in-window dropdown panels under their controls.
struct PopoverAnchorKey: PreferenceKey {
    static let defaultValue: [PopoverKind: Anchor<CGRect>] = [:]
    static func reduce(value: inout [PopoverKind: Anchor<CGRect>], nextValue: () -> [PopoverKind: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func popoverAnchor(_ kind: PopoverKind) -> some View {
        anchorPreference(key: PopoverAnchorKey.self, value: .bounds) { [kind: $0] }
    }
}

/// Keyboard navigation for a list of `count` rows.
struct ListKeyboardNavigation: ViewModifier {
    let count: Int
    @Binding var highlighted: Int
    var onSelect: (Int) -> Void
    var onDigit: ((Int) -> Void)? = nil
    var onClose: () -> Void

    func body(content: Content) -> some View {
        content
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            .onKeyPress(.return) {
                guard count > 0 else { return .ignored }
                onSelect(highlighted); return .handled
            }
            .onKeyPress(.escape) { onClose(); return .handled }
            .onKeyPress(characters: .decimalDigits, phases: .down) { press in
                guard let onDigit, let digit = Int(press.characters), digit >= 1 else { return .ignored }
                onDigit(digit); return .handled
            }
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        guard count > 0 else { return .ignored }
        highlighted = (highlighted + delta + count) % count
        return .handled
    }
}

extension View {
    func listKeyboardNavigation(count: Int, highlighted: Binding<Int>, onSelect: @escaping (Int) -> Void,
                                onDigit: ((Int) -> Void)? = nil, onClose: @escaping () -> Void) -> some View {
        modifier(ListKeyboardNavigation(count: count, highlighted: highlighted, onSelect: onSelect,
                                        onDigit: onDigit, onClose: onClose))
    }
}
