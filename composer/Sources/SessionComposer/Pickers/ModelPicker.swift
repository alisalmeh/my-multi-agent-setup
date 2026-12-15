import SwiftUI

struct ModelPicker: View {
    @Bindable var model: ComposerModel
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    /// nil entry = "Default" (no override).
    private var entries: [ModelOption?] { [nil] + (model.catalog?.models ?? []).map { Optional($0) } }

    var body: some View {
        PopoverSurface(width: 320) {
            HStack {
                SectionLabel(text: "Model")
                Spacer()
                refreshButton.padding(.trailing, 4).padding(.top, 4)
            }
            ForEach(Array(entries.enumerated()), id: \.offset) { index, option in
                row(option, index: index)
            }
            if let missing = unavailableSelection {
                PickerRowView(title: missing, subtitle: "Not in the current model list",
                              isSelected: true, isEnabled: false) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.Palette.warning)
                }
            }
            Divider1()
            statusFooter
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .listKeyboardNavigation(count: entries.count, highlighted: $highlighted,
                                onSelect: { choose(entries[$0]) },
                                onDigit: { digit in
                                    // 1 = Default, 2… = models, as in Claude Desktop.
                                    if digit <= entries.count { choose(entries[digit - 1]) }
                                },
                                onClose: { model.popover = nil })
        .onAppear {
            highlighted = entries.firstIndex { $0?.id == model.model } ?? 0
            focused = true
        }
    }

    private func row(_ option: ModelOption?, index: Int) -> some View {
        let title = option?.displayName ?? "Default"
        let subtitle: String = {
            guard let option else { return model.defaultModelDescription }
            return option.detail
        }()
        return PickerRowView(title: title, subtitle: subtitle,
                             tag: option?.isProviderDefault == true ? "Recommended" : nil,
                             tagColor: Theme.Palette.success.opacity(0.85),
                             isSelected: option?.id == model.model,
                             isHighlighted: index == highlighted) {
            if index < 9 {
                Text("\(index + 1)")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textMuted)
            }
        }
        .onHover { if $0 { highlighted = index } }
        .onTapGesture { choose(option) }
        .accessibilityAction { choose(option) }
    }

    private var unavailableSelection: String? {
        guard let id = model.model, model.catalog?.model(id) == nil else { return nil }
        return id
    }

    private var refreshButton: some View {
        Button {
            model.refreshCatalog(model.agent.provider)
        } label: {
            if model.status == .refreshing || model.status == .loading {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: "arrow.clockwise")
            }
        }
        .buttonStyle(IconButtonStyle())
        .help("Refresh model list")
        .accessibilityLabel("Refresh model list")
    }

    @ViewBuilder private var statusFooter: some View {
        let (icon, color, text) = statusText
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon).font(.system(size: 10)).foregroundStyle(color).padding(.top, 1)
            Text(text)
                .font(Theme.Typeface.caption)
                .foregroundStyle(Theme.Palette.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var statusText: (String, Color, String) {
        let catalog = model.catalog
        let age = catalog.map { RelativeTime.string($0.fetchedAt) } ?? ""
        let version = catalog?.agentVersion.map { " \($0)" } ?? ""
        switch model.status {
        case .failed(let reason):
            if catalog != nil {
                return ("exclamationmark.triangle", Theme.Palette.warning,
                        "Couldn't refresh — list from \(age) may be outdated. \(reason)")
            }
            return ("exclamationmark.triangle", Theme.Palette.warning,
                    "Model discovery failed: \(reason) Default stays available.")
        case .loading:
            return ("clock", Theme.Palette.textMuted, "Discovering models…")
        case .refreshing, .ready:
            guard let catalog else { return ("clock", Theme.Palette.textMuted, "Discovering models…") }
            switch catalog.source {
            case .live:
                return ("checkmark.circle", Theme.Palette.success, "Live from Codex\(version) · \(age)")
            case .cached:
                return ("clock", Theme.Palette.textMuted, "Cached list from \(age) · refreshing")
            case .documented:
                return ("info.circle", Theme.Palette.textMuted,
                        "Official Claude Code aliases. Availability for this account isn't verified.")
            }
        }
    }

    private func choose(_ option: ModelOption?) {
        model.selectModel(option?.id)
        model.popover = nil
    }
}
