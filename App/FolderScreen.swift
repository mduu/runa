import DesignSystem
import FeatureGit
import FeatureLibrary
import RunaCore
import SwiftUI

/// The page of a repository or a worktree: where its changes are, and which files changed.
struct FolderScreen: View {
    let model: AppModel
    let root: URL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                title
                if let status = model.library.roots[root.path]?.status {
                    card { ChangeSteps(model: model, state: ChangeState(status)) {} }
                    changes(status)
                } else {
                    Text("This folder has no git repository. Choose a file in the sidebar.").foregroundStyle(.secondary)
                }
                Button("New File…", systemImage: "doc.badge.plus") { model.requestNewFile() }
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .background(RunaColor.surfacePrimary)
    }

    private var title: some View {
        let place = model.library.location(of: root)
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: place?.folder.name ?? root.lastPathComponent).font(.largeTitle.bold())
            Text(verbatim: root.path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                .lineLimit(1).truncationMode(.middle)
        }
    }

    @ViewBuilder private func changes(_ status: RepositoryStatus) -> some View {
        let markdown = status.markdownChanges
        let others = status.changes.count - markdown.count
        if !status.changes.isEmpty {
            card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Changed files").font(.headline)
                    ForEach(markdown) { change in row(change) }
                    if others > 0 {
                        Text(others == 1 ? "1 file that is not Markdown" : "\(others) files that are not Markdown")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func row(_ change: GitFileChange) -> some View {
        Button {
            Task { await model.show(DocumentID(root: root, path: change.path)) }
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: change.state.letter).font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(change.state.color).frame(width: 16)
                Text(verbatim: change.path).lineLimit(1).truncationMode(.head)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(change.state == .deleted)
        .help(change.state == .deleted ? "This file is deleted" : "Open this file")
    }

    private func card(@ViewBuilder content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return content().padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(RunaColor.surfaceElevated, in: shape)
            .overlay { shape.strokeBorder(RunaColor.hairline) }
    }
}

/// Git for one working copy, in the context menu of its row.
struct GitMenuItems: View {
    let model: AppModel
    let root: URL

    var body: some View {
        if let status = model.library.roots[root.path]?.status {
            let isOff = model.git.running != nil || status.operation != nil
            Divider()
            Button("Commit…") { model.requestCommit(.init(url: root)) }.disabled(isOff || status.changes.isEmpty)
            Button("Pull") { Task { await model.git.pull(root) } }.disabled(isOff || status.upstream == nil)
            Button(status.upstream == nil ? "Publish the Branch" : "Push") { Task { await model.git.push(root) } }
                .disabled(isOff || status.branch == nil || (status.upstream != nil && status.ahead == 0))
            PullRequestButtonsInMenu(model: model, root: root)
            Button("Check the Server for New Commits") { Task { await model.git.fetch(root) } }
                .disabled(model.git.running != nil)
            Divider()
        }
    }
}

/// In a menu, the copy button is an item with a text.
struct PullRequestButtonsInMenu: View {
    let model: AppModel
    let root: URL

    var body: some View {
        if let known = model.knownPullRequest(for: root) {
            Button("Open Pull Request \(known.number)") { NSWorkspace.shared.open(known.url) }
            Button("Copy the Link of the Pull Request") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(known.url.absoluteString, forType: .string)
            }
        } else {
            PullRequestButtons(model: model, root: root)
        }
    }
}
