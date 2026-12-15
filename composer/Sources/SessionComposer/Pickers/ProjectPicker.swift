import SwiftUI

struct ProjectPicker: View {
    @Bindable var model: ComposerModel
    @State private var highlighted = 0
    @FocusState private var searchFocused: Bool

    private struct Entry: Identifiable {
        var project: Project
        var section: String
        var id: String { section + project.path }
    }

    private var entries: [Entry] {
        let query = model.projectSearch.trimmingCharacters(in: .whitespaces).lowercased()
        func matches(_ p: Project) -> Bool {
            query.isEmpty || p.name.lowercased().contains(query) || p.abbreviatedPath.lowercased().contains(query)
        }
        let favorites = model.favoriteProjects.filter(matches)
        let favoritePaths = Set(favorites.map(\.path))
        let recents = model.recentProjects.filter { matches($0) && !favoritePaths.contains($0.path) }
        return favorites.map { Entry(project: $0, section: "Favorites") }
            + recents.map { Entry(project: $0, section: "Recent") }
    }

    var body: some View {
        let entries = self.entries
        PopoverSurface(width: 380) {
            searchField
            Divider1()
            if entries.isEmpty {
                Text(model.projectSearch.isEmpty ? "No recent projects yet." : "No matching projects.")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textMuted)
                    .padding(10)
            }
            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    if index == 0 || entries[index - 1].section != entry.section {
                        SectionLabel(text: entry.section)
                    }
                    ProjectRow(project: entry.project,
                               isSelected: entry.project.path == model.project?.path,
                               isHighlighted: index == highlighted,
                               compact: true,
                               onFavorite: { model.toggleFavorite(entry.project) },
                               onRemove: entry.section == "Recent" ? { model.removeRecent(entry.project) } : nil)
                        .onHover { if $0 { highlighted = index } }
                        .onTapGesture { choose(entry.project) }
                        .accessibilityAction { choose(entry.project) }
                }
            }
            Divider1()
            Button { model.browse() } label: {
                PickerRowView(title: "Browse for folder…") {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .frame(width: 16)
                } trailing: {
                    Text("⌘O").font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textMuted)
                }
            }
            .buttonStyle(.plain)
        }
        .onAppear { searchFocused = true; highlighted = 0 }
        .onChange(of: model.projectSearch) { highlighted = 0 }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textMuted)
            TextField("Search projects", text: $model.projectSearch)
                .textFieldStyle(.plain)
                .font(Theme.Typeface.control)
                .foregroundStyle(Theme.Palette.textPrimary)
                .focused($searchFocused)
                .accessibilityLabel("Search projects")
                .listKeyboardNavigation(count: entries.count, highlighted: $highlighted,
                                        onSelect: { if $0 < entries.count { choose(entries[$0].project) } },
                                        onClose: { model.popover = nil })
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
    }

    private func choose(_ project: Project) {
        model.selectProject(project)
        model.projectSearch = ""
        model.popover = nil
    }
}

/// Project row shared by the picker popover and the recent list.
struct ProjectRow: View {
    let project: Project
    var isSelected = false
    var isHighlighted = false
    var compact = false
    var onFavorite: () -> Void
    var onRemove: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isSelected ? "folder.fill" : "folder")
                .font(.system(size: 13))
                .foregroundStyle(isSelected ? Theme.Palette.textPrimary : Theme.Palette.textMuted)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(project.name)
                        .font(compact ? Theme.Typeface.control : Theme.Typeface.body)
                        .foregroundStyle(project.exists ? Theme.Palette.textPrimary : Theme.Palette.textMuted)
                        .lineLimit(1)
                    if project.isGitRepository {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Theme.Palette.textMuted)
                            .help("Git repository")
                            .accessibilityLabel("Git repository")
                    }
                    if !project.exists {
                        Text("Missing").font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.error)
                    }
                }
                Text(project.abbreviatedPath)
                    .font(Theme.Typeface.path)
                    .foregroundStyle(Theme.Palette.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            trailing
                .transaction { $0.animation = nil }
        }
        .padding(.horizontal, 10)
        .frame(height: compact ? 44 : 46)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
            .fill(isSelected && !compact ? Theme.Palette.elevated
                  : (hovering || isHighlighted ? (compact ? Theme.Palette.rowHighlight : Theme.Palette.hover) : .clear)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .motion(Theme.Motion.quick, value: hovering)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(project.name), \(project.abbreviatedPath)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private var trailing: some View {
        HStack(spacing: 4) {
            if hovering || isHighlighted {
                Button(action: onFavorite) {
                    Image(systemName: project.isFavorite ? "star.fill" : "star")
                }
                .buttonStyle(IconButtonStyle(tint: project.isFavorite ? Theme.Palette.warning : Theme.Palette.textMuted))
                .help(project.isFavorite ? "Unpin from favorites" : "Pin to favorites")
                .accessibilityLabel(project.isFavorite ? "Unpin \(project.name)" : "Pin \(project.name)")
                if let onRemove {
                    Button(action: onRemove) { Image(systemName: "xmark") }
                        .buttonStyle(IconButtonStyle())
                        .help("Remove from recents")
                        .accessibilityLabel("Remove \(project.name) from recents")
                }
            } else {
                if project.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.Palette.warning.opacity(0.8))
                        .accessibilityLabel("Favorite")
                }
                if !compact || project.lastOpened != nil {
                    Text(RelativeTime.string(project.lastOpened))
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.textMuted)
                        .monospacedDigit()
                }
            }
        }
    }
}
