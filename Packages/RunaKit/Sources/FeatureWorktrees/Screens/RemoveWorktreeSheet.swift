import DesignSystem
import RunaCore
import SwiftUI

/// Shows what goes with a worktree, then removes it (container).
public struct RemoveWorktreeSheet: View {
    private let removal: WorktreesModel.Removal
    private let isWorking: Bool
    private let remove: () -> Void
    @Environment(\.dismiss) private var dismiss

    public init(removal: WorktreesModel.Removal, isWorking: Bool, remove: @escaping () -> Void) {
        self.removal = removal
        self.isWorking = isWorking
        self.remove = remove
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Remove the worktree \(removal.worktree.displayName)?").font(.headline)
            RemovalDetailsView(
                path: removal.worktree.url.path, isRunas: removal.record != nil, contents: removal.contents,
                sessions: removal.sessions)
            HStack {
                if isWorking { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(losesSomething ? "Remove and Lose This" : "Remove", role: .destructive, action: remove)
                    .disabled(isWorking)
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private var losesSomething: Bool {
        !removal.contents.lostFiles.isEmpty
            || (removal.contents.branch == nil && removal.contents.ownCommits?.isEmpty == false)
    }
}

/// The files and commits of a worktree that is about to go (pure).
struct RemovalDetailsView: View {
    let path: String
    let isRunas: Bool
    let contents: WorktreeContents
    let sessions: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: (path as NSString).abbreviatingWithTildeInPath)
                .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            if !isRunas { Text("Runa did not make this worktree.") }
            if contents.changedFiles == nil { Text("Git could not read the state of this worktree.") }
            if let files = contents.changedFiles, !files.isEmpty {
                list("These files are not committed:", files)
                if !isRunas { Text("Git will refuse to remove the worktree. Commit or delete the files first.") }
            }
            if let files = contents.ignoredMarkdown, !files.isEmpty {
                list("These files are ignored by git and go too:", files)
            }
            if let commits = contents.ownCommits, !commits.isEmpty {
                if let branch = contents.branch {
                    list("These commits are only on the branch \(branch). The branch stays:", commits)
                } else {
                    list("These commits are on no branch. They will be lost:", commits)
                }
            }
            if sessions > 0 { Text("Its terminal tabs close: \(sessions).") }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func list(_ title: LocalizedStringKey, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        Text(verbatim: item).font(.system(size: 12, design: .monospaced)).lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
            .frame(height: min(140, CGFloat(items.count) * 17 + 18))
            .background(RunaColor.brandTint, in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

#Preview {
    var contents = WorktreeContents()
    contents.changedFiles = ["specs/export.md"]
    contents.ignoredMarkdown = ["CLAUDE.local.md"]
    contents.ownCommits = ["1a2b3c4 Describe the export"]
    contents.branch = "runa/export"
    return RemovalDetailsView(path: "/trees/runa/export", isRunas: true, contents: contents, sessions: 1)
        .padding().frame(width: 520)
}
