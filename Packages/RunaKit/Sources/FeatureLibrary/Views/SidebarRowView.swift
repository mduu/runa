import DesignSystem
import RunaCore
import SwiftUI

/// One row of the library (pure).
struct SidebarRowView: View {
    let row: SidebarRow
    /// Set for a worktree that Runa made.
    var mark: WorktreeMark?
    /// Claude changed the file, and the user did not accept or commit it yet.
    var isByClaude = false
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            disclosure
            icon
            Text(title)
                .lineLimit(1)
                .truncationMode(.middle)
                .fontWeight(isHeading ? .semibold : .regular)
                .foregroundStyle(isQuiet ? .secondary : .primary)
            Spacer(minLength: 4)
            trailing
        }
        .padding(.leading, CGFloat(row.depth) * 12)
        .contentShape(Rectangle())
        .help(help)
    }

    @ViewBuilder private var disclosure: some View {
        if let isExpanded = row.isExpanded {
            Button(action: toggle) {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 12, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "Collapse" : "Expand")
        } else {
            Color.clear.frame(width: 12, height: 1)
        }
    }

    @ViewBuilder private var icon: some View {
        switch row.kind {
        case .repository: Image(systemName: "shippingbox").rowColor(RunaColor.brandPrimary)
        case .worktree(_, let worktree, let isCurrent, _):
            Image(systemName: worktree.isMain ? "house" : "arrow.triangle.branch")
                .rowColor(isCurrent || mark != nil ? RunaColor.brandPrimary : .secondary)
                .padding(.horizontal, 2)
                .background(
                    mark == nil ? .clear : RunaColor.brandPrimary.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
        case .directory: Image(systemName: "folder").rowColor(.secondary)
        case .file: Image(systemName: "doc.text").rowColor(.secondary)
        case .empty: EmptyView()
        }
    }

    private var title: String {
        switch row.kind {
        case .repository(let folder, _, _): folder.name
        case .worktree(_, let worktree, _, _): worktree.displayName
        case .directory(_, _, let name, _): name
        case .file(let document, _): document.name
        case .empty: String(localized: "No Markdown files")
        }
    }

    private var help: String {
        switch row.kind {
        case .repository(let folder, let isMissing, _):
            isMissing ? String(localized: "This folder is gone: \(folder.url.path)") : folder.url.path
        case .worktree(_, let worktree, _, _):
            switch mark {
            case .madeByRuna: String(localized: "Made by Runa. It goes after the work is merged and pushed.")
            case .unusedWithWork:
                String(localized: "Not used for a week. It has files or commits that a removal would lose.")
            case nil: worktree.url.path
            }
        case .directory(_, let path, _, _): path
        case .file(let document, _): document.path
        case .empty(let root): root.path
        }
    }

    private var isHeading: Bool {
        switch row.kind {
        case .repository: true
        case .worktree(_, _, let isCurrent, _): isCurrent
        default: false
        }
    }

    private var isQuiet: Bool {
        switch row.kind {
        case .repository(_, let isMissing, _): isMissing
        case .empty: true
        default: false
        }
    }

    @ViewBuilder private var trailing: some View {
        switch row.kind {
        case .repository(_, _, let status):
            if let status { StatusBadge(status: status, showsBranch: true) }
        case .worktree(_, _, _, let status):
            if mark == .unusedWithWork {
                Image(systemName: "clock.badge.exclamationmark").foregroundStyle(RunaColor.accentEmber)
                    .accessibilityLabel("Not used for a week")
            }
            if let status { StatusBadge(status: status, showsBranch: false) }
        case .directory(_, _, _, let hasChanges):
            if hasChanges {
                Circle().fill(RunaColor.gitModified).frame(width: 5, height: 5)
                    .accessibilityLabel("Contains changes")
            }
        case .file(_, let state):
            if isByClaude {
                Image(systemName: "sparkles").font(.caption2).foregroundStyle(AIAccent.outline)
                    .help("Changed by Claude").accessibilityLabel("Changed by Claude")
            }
            if let state {
                Text(verbatim: state.letter)
                    .font(.caption2.monospaced().weight(.bold))
                    .rowColor(state.color)
                    .frame(width: 16, height: 16)
                    .background(
                        state.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                    .accessibilityLabel(state.rawValue)
            }
        case .empty: EmptyView()
        }
    }
}

extension GitFileState {
    public var color: Color {
        switch self {
        case .modified, .renamed: RunaColor.gitModified
        case .added, .untracked: RunaColor.gitAdded
        case .deleted, .conflicted: RunaColor.gitDeleted
        }
    }
}

/// On the filled background of the selected row, all colours become white. Only a view inside the row gets the change of
/// the environment, not the row itself.
private struct RowColor: ViewModifier {
    let color: Color
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View {
        content.foregroundStyle(prominence == .increased ? .white : color)
    }
}

extension View {
    fileprivate func rowColor(_ color: Color) -> some View { modifier(RowColor(color: color)) }
}

/// Branch, changed Markdown files and distance to the upstream (pure).
struct StatusBadge: View {
    let status: RepositoryStatus
    let showsBranch: Bool
    @Environment(\.backgroundProminence) private var prominence

    private func color(_ color: Color) -> Color { prominence == .increased ? .white : color }

    var body: some View {
        HStack(spacing: 5) {
            if status.operation != nil {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(color(RunaColor.accentEmber))
                    .help("A rebase or merge is in progress")
            }
            if showsBranch, let branch = status.branch {
                Text(branch).lineLimit(1).truncationMode(.middle)
            }
            if status.ahead > 0 {
                Text(verbatim: "↑\(status.ahead)").fontWeight(.semibold).foregroundStyle(color(RunaColor.accentEmber))
                    .help(status.ahead == 1 ? "1 commit to push" : "\(status.ahead) commits to push")
            }
            if status.behind > 0 {
                Text(verbatim: "↓\(status.behind)").fontWeight(.semibold).foregroundStyle(color(RunaColor.brandPrimary))
                    .help(status.behind == 1 ? "1 new commit to pull" : "\(status.behind) new commits to pull")
            }
            if !status.markdownChanges.isEmpty {
                Text(verbatim: "\(status.markdownChanges.count)")
                    .fontWeight(.semibold)
                    .foregroundStyle(color(RunaColor.brandPrimary))
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(color(RunaColor.brandPrimary).opacity(0.14), in: Capsule())
                    .help("Changed Markdown files")
            }
        }
        .font(.caption)
        .foregroundStyle(color(.secondary))
    }
}

#Preview {
    let folder = LibraryFolder(url: URL(fileURLWithPath: "/code/runa"))
    let root = folder.url
    let status = RepositoryStatus(
        branch: "main", ahead: 1, changes: [GitFileChange(path: "specs/ux.md", state: .modified)])
    List {
        SidebarRowView(
            row: SidebarRow(
                id: "1", depth: 0, kind: .repository(folder, isMissing: false, status: status), isExpanded: true),
            toggle: {})
        SidebarRowView(
            row: SidebarRow(
                id: "2", depth: 1,
                kind: .directory(root: root, path: "specs", name: "specs", hasChanges: true), isExpanded: true),
            toggle: {})
        SidebarRowView(
            row: SidebarRow(
                id: "3", depth: 2, kind: .file(DocumentID(root: root, path: "specs/ux.md"), state: .modified),
                isExpanded: nil), toggle: {})
    }
    .frame(width: 280)
}
