import SwiftUI

struct EffortPicker: View {
    @Bindable var model: ComposerModel
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private var levels: [EffortOption] { model.availableEfforts.filter { !$0.isSpecialMode } }
    private var modes: [EffortOption] { model.availableEfforts.filter(\.isSpecialMode) }
    /// nil = Default; then ordinary levels; then special modes.
    private var entries: [EffortOption?] { [nil] + levels.map { Optional($0) } + modes.map { Optional($0) } }

    var body: some View {
        PopoverSurface(width: 340) {
            SectionLabel(text: "Reasoning effort")
            if model.availableEfforts.isEmpty {
                Text(model.status == .loading ? "Discovering supported levels…"
                                              : "No effort levels reported for this model.")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textMuted)
                    .padding(10)
            }
            ForEach(Array(entries.enumerated()), id: \.offset) { index, option in
                if index == levels.count + 1, !modes.isEmpty {
                    Divider1()
                    SectionLabel(text: "Special modes")
                }
                row(option, index: index)
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .listKeyboardNavigation(count: entries.count, highlighted: $highlighted,
                                onSelect: { choose(entries[$0]) },
                                onDigit: { if $0 <= entries.count { choose(entries[$0 - 1]) } },
                                onClose: { model.popover = nil })
        .onAppear {
            highlighted = entries.firstIndex { $0?.id == model.effort } ?? 0
            focused = true
        }
    }

    private func row(_ option: EffortOption?, index: Int) -> some View {
        PickerRowView(title: option?.label ?? "Default",
                      subtitle: option?.detail ?? model.defaultEffortDescription,
                      tag: option?.higherUsage == true ? "Higher usage" : nil,
                      tagColor: Theme.Palette.warning.opacity(0.8),
                      isSelected: option?.id == model.effort,
                      isHighlighted: index == highlighted) {
            if option?.isSpecialMode == true {
                Image(systemName: "infinity").font(.system(size: 11)).foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: 18)
            } else {
                EffortMeter(level: EffortMeter.level(for: option?.id))
            }
        } trailing: {
            EmptyView()
        }
        .onHover { if $0 { highlighted = index } }
        .onTapGesture { choose(option) }
        .accessibilityAction { choose(option) }
    }


    private func choose(_ option: EffortOption?) {
        model.selectEffort(option?.id)
        model.popover = nil
    }
}
