import SwiftUI

struct AgentPicker: View {
    @Bindable var model: ComposerModel
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private let agents = AgentID.allCases

    var body: some View {
        PopoverSurface(width: 290) {
            SectionLabel(text: "Agent & account")
            ForEach(Array(agents.enumerated()), id: \.element) { index, agent in
                PickerRowView(title: agent.label, subtitle: agent.descriptor,
                              isSelected: agent == model.agent, isHighlighted: index == highlighted) {
                    AgentTile(agent: agent, size: 28)
                } trailing: {
                    Text("⌘\(String(agent.shortcutDigit))")
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.textMuted)
                }
                .onHover { if $0 { highlighted = index } }
                .onTapGesture { choose(agent) }
                .accessibilityAction { choose(agent) }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .listKeyboardNavigation(count: agents.count, highlighted: $highlighted,
                                onSelect: { choose(agents[$0]) },
                                onDigit: { if $0 <= agents.count { choose(agents[$0 - 1]) } },
                                onClose: { model.popover = nil })
        .onAppear {
            highlighted = agents.firstIndex(of: model.agent) ?? 0
            focused = true
        }
    }

    private func choose(_ agent: AgentID) {
        model.selectAgent(agent)
        model.popover = nil
    }
}
