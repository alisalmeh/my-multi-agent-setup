import SwiftUI
import UniformTypeIdentifiers

struct ComposerView: View {
    @Bindable var model: ComposerModel
    @State private var dropTargeted = false

    var body: some View {
        GeometryReader { geo in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    Spacer(minLength: Theme.Space.xl)
                    WelcomeHeader(agent: model.agent)
                    Spacer().frame(height: 28)
                    ComposerCard(model: model, dropTargeted: dropTargeted)
                    StatusLine(model: model)
                    Spacer().frame(height: Theme.Space.xl)
                    RecentProjectsView(model: model)
                    Spacer(minLength: Theme.Space.lg)
                    KeyboardHints()
                        .padding(.bottom, Theme.Space.md)
                }
                .frame(maxWidth: Theme.contentWidth)
                .padding(.horizontal, geo.size.width < 720 ? Theme.Space.lg : Theme.Space.xxl)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollIndicators(.automatic)
        }
        .background(Theme.Palette.windowBackground.ignoresSafeArea())
        .overlayPreferenceValue(PopoverAnchorKey.self) { anchors in
            DropdownHost(model: model, anchors: anchors)
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in model.selectFolder(url) }
            }
            return true
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: Dropdown panels

/// Hosts the open dropdown inside the window (Claude Desktop style: no arrow,
/// solid surface), below its control when there is room, otherwise above.
private struct DropdownHost: View {
    @Bindable var model: ComposerModel
    let anchors: [PopoverKind: Anchor<CGRect>]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if let kind = model.popover, let anchor = anchors[kind] {
                    let rect = geo[anchor]
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture { model.popover = nil }
                        .accessibilityHidden(true)
                    panel(kind, rect: rect, size: geo.size)
                        .id(kind)
                        .transition(reduceMotion ? .opacity
                                    : .opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                }
            }
            .motion(Theme.Motion.quick, value: model.popover)
        }
    }

    private func width(_ kind: PopoverKind) -> CGFloat {
        switch kind {
        case .project: return 380
        case .agent: return 290
        case .model: return 340
        case .effort: return 340
        }
    }

    @ViewBuilder private func content(_ kind: PopoverKind) -> some View {
        switch kind {
        case .project: ProjectPicker(model: model)
        case .agent: AgentPicker(model: model)
        case .model: ModelPicker(model: model)
        case .effort: EffortPicker(model: model)
        }
    }

    private func panel(_ kind: PopoverKind, rect: CGRect, size: CGSize) -> some View {
        let w = width(kind)
        let margin: CGFloat = 10
        let preferredX = kind == .project ? rect.minX : rect.maxX - w
        let x = min(max(preferredX, margin), size.width - w - margin)
        let below = size.height - rect.maxY - 6 - margin
        let above = rect.minY - 6 - margin
        let placeBelow = below >= 300 || below >= above
        return VStack(spacing: 0) {
            if !placeBelow { Spacer(minLength: 0) }
            content(kind)
            if placeBelow { Spacer(minLength: 0) }
        }
        .frame(width: w, height: max(placeBelow ? below : above, 120))
        .offset(x: x, y: placeBelow ? rect.maxY + 6 : rect.minY - 6 - max(above, 120))
    }
}

// MARK: Welcome

private struct WelcomeHeader: View {
    let agent: AgentID

    var body: some View {
        VStack(spacing: Theme.Space.md) {
            BrandGlyph(mark: agent.mark, color: agent.accent, size: 34)
                .id(agent)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            Text("What are we building today?")
                .font(Theme.Typeface.welcome)
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
        }
        .motion(Theme.Motion.standard, value: agent)
    }
}

// MARK: Composer

private struct ComposerCard: View {
    @Bindable var model: ComposerModel
    let dropTargeted: Bool
    @State private var editorHeight: CGFloat = 22
    @State private var focused = false

    private let minEditorHeight: CGFloat = 66
    private let maxEditorHeight: CGFloat = 240

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if model.prompt.isEmpty {
                    Text("Describe a task, explore an idea, or start building…")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.Palette.textPlaceholder)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                PromptEditor(text: $model.prompt,
                             height: $editorHeight,
                             isFocused: $focused,
                             accent: NSColor(model.agent.accent),
                             focusToken: model.promptFocusToken,
                             onSubmit: { model.start() },
                             onCancel: { model.cancel() })
                    .frame(height: min(max(editorHeight, minEditorHeight), maxEditorHeight))
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)

            ComposerToolbar(model: model)
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 10)
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.composer, style: .continuous)
                .fill(Theme.Palette.composerBackground)
                .shadow(color: .black.opacity(focused ? 0.32 : 0.22), radius: focused ? 22 : 16, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.composer, style: .continuous)
                .strokeBorder(borderColor, lineWidth: dropTargeted ? 1.5 : 1)
        )
        .overlay {
            if dropTargeted {
                Label("Drop a folder to select it", systemImage: "folder.badge.plus")
                    .font(Theme.Typeface.controlMedium)
                    .foregroundStyle(model.agent.accent)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(Theme.Palette.elevated))
            }
        }
        .motion(Theme.Motion.standard, value: focused)
        .motion(Theme.Motion.quick, value: dropTargeted)
        .motion(Theme.Motion.quick, value: editorHeight)
    }

    private var borderColor: Color {
        if dropTargeted { return model.agent.accent.opacity(0.8) }
        return focused ? model.agent.accent.opacity(0.32) : Theme.Palette.border
    }
}

private struct ComposerToolbar: View {
    @Bindable var model: ComposerModel

    var body: some View {
        HStack(spacing: 2) {
            projectChip
            Spacer(minLength: Theme.Space.xs)
            ViewThatFits(in: .horizontal) {
                trailingControls(compact: false)
                trailingControls(compact: true)
            }
        }
    }


    private var projectChip: some View {
        Button { model.toggle(.project) } label: {
            HStack(spacing: 6) {
                Image(systemName: model.project == nil ? "folder.badge.plus" : "folder")
                    .font(.system(size: 12.5))
                Text(model.project?.name ?? "Select folder")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(model.project == nil ? model.agent.accent : Theme.Palette.textPrimary)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textMuted)
            }
        }
        .buttonStyle(ChipButtonStyle(isActive: model.popover == .project))
        .help(model.project?.abbreviatedPath ?? "Choose the project folder (⌘F)")
        .accessibilityLabel(model.project.map { "Project: \($0.name)" } ?? "Select folder")
        .popoverAnchor(.project)
        .layoutPriority(1)
    }

    private func trailingControls(compact: Bool) -> some View {
        HStack(spacing: 2) {
            Button { model.toggle(.agent) } label: {
                HStack(spacing: 6) {
                    BrandGlyph(mark: model.agent.mark, color: model.agent.accent, size: 13)
                    if !compact { Text(model.agent.label).lineLimit(1) }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textMuted)
                }
            }
            .buttonStyle(ChipButtonStyle(isActive: model.popover == .agent))
            .help("Agent & account (\(AgentID.shortcutRange))")
            .accessibilityLabel("Agent: \(model.agent.label)")
            .popoverAnchor(.agent)

            Button { model.toggle(.model) } label: {
                HStack(spacing: 5) {
                    Text(model.modelChipLabel).lineLimit(1)
                        .foregroundStyle(model.model == nil ? Theme.Palette.textSecondary : Theme.Palette.textPrimary)
                    if model.blockingIssue != nil, model.selectedModel == nil, model.model != nil {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9)).foregroundStyle(Theme.Palette.warning)
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textMuted)
                }
            }
            .buttonStyle(ChipButtonStyle(isActive: model.popover == .model))
            .help("Model (⇧⌘M)")
            .accessibilityLabel("Model: \(model.modelChipLabel)")
            .popoverAnchor(.model)

            Button { model.toggle(.effort) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bolt").font(.system(size: 11))
                    if !compact || model.effort != nil {
                        Text(model.effortChipLabel).lineLimit(1)
                            .foregroundStyle(model.effort == nil ? Theme.Palette.textSecondary : Theme.Palette.textPrimary)
                    }
                }
            }
            .buttonStyle(ChipButtonStyle(isActive: model.popover == .effort))
            .help("Reasoning effort (⇧⌘E)")
            .accessibilityLabel("Reasoning effort: \(model.effortChipLabel)")
            .popoverAnchor(.effort)

            SendButton(model: model).padding(.leading, 6)
        }
        .fixedSize()
    }
}

private struct SendButton: View {
    @Bindable var model: ComposerModel
    @State private var hovering = false

    var body: some View {
        Button { model.start() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.Radius.send, style: .continuous)
                    .fill(model.canStart ? model.agent.accent : Theme.Palette.elevated)
                    .brightness(hovering && model.canStart ? 0.06 : 0)
                if model.isLaunching {
                    ProgressView().controlSize(.small).tint(model.agent.onAccent)
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(model.canStart ? model.agent.onAccent : Theme.Palette.textMuted)
                }
            }
            .frame(width: 32, height: 32)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.send))
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!model.canStart)
        .onHover { hovering = $0 }
        .help(model.blockingIssue ?? "Start session (⌘↩)")
        .accessibilityLabel("Start session")
        .accessibilityHint(model.blockingIssue ?? "Opens a new cmux workspace")
        .motion(Theme.Motion.quick, value: model.canStart)
        .motion(Theme.Motion.standard, value: model.agent)
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .motion(Theme.Motion.quick, value: configuration.isPressed)
    }
}

/// One quiet line under the composer: launch errors or why Start is disabled.
private struct StatusLine: View {
    @Bindable var model: ComposerModel

    var body: some View {
        HStack(spacing: 6) {
            if let error = model.errorMessage {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.Palette.error)
                Text(error).foregroundStyle(Theme.Palette.error)
            } else if let issue = model.blockingIssue, model.project != nil {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.Palette.warning)
                Text(issue).foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer()
        }
        .font(Theme.Typeface.secondary)
        .padding(.horizontal, 6)
        .padding(.top, 10)
        .frame(height: model.errorMessage == nil && model.blockingIssue == nil ? 8 : 30)
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Recents

private struct RecentProjectsView: View {
    @Bindable var model: ComposerModel
    private let collapsedCount = 4

    var body: some View {
        let recents = model.recentProjects
        let favorites = model.favoriteProjects.filter { fav in !recents.contains { $0.path == fav.path } }
        let all = recents + favorites
        let visible = model.showAllRecents ? all : Array(all.prefix(collapsedCount))

        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Recent projects")
                    .font(Theme.Typeface.sectionLabel)
                    .foregroundStyle(Theme.Palette.textMuted)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { model.browse() } label: {
                    Label("Browse…", systemImage: "folder.badge.plus").labelStyle(.titleAndIcon)
                }
                .buttonStyle(QuietButtonStyle())
                .help("Choose any folder (⌘O)")
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)

            if all.isEmpty {
                Text("Projects you open appear here. Browse or drop a folder onto the window.")
                    .font(Theme.Typeface.secondary)
                    .foregroundStyle(Theme.Palette.textMuted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }

            ForEach(visible) { project in
                ProjectRow(project: project,
                           isSelected: project.path == model.project?.path,
                           onFavorite: { model.toggleFavorite(project) },
                           onRemove: recents.contains(project) ? { model.removeRecent(project) } : nil)
                    .gesture(TapGesture(count: 2).onEnded { model.launch(project) })
                    .simultaneousGesture(TapGesture(count: 1).onEnded { model.selectProject(project) })
                    .accessibilityAction { model.selectProject(project) }
                    .accessibilityAction(named: "Start session here") { model.launch(project) }
                    .help("Click to select · double-click to start")
            }

            if all.count > collapsedCount {
                Button {
                    withMotion { model.showAllRecents.toggle() }
                } label: {
                    Text(model.showAllRecents ? "Show fewer" : "Show all \(all.count)")
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.leading, 4)
                .padding(.top, 2)
            }
        }
    }
}

private struct KeyboardHints: View {
    var body: some View {
        HStack(spacing: Theme.Space.md) {
            KeyHint(keys: "⌘↩", label: "Start")
            KeyHint(keys: "⌘O", label: "Browse")
            KeyHint(keys: "⌘F", label: "Projects")
            KeyHint(keys: AgentID.shortcutRange, label: "Agent")
            KeyHint(keys: "esc", label: "Close")
        }
        .opacity(0.85)
    }
}
