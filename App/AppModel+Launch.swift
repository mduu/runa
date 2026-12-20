import FeatureEditor
import FeatureGit
import FeatureUpdates
import Foundation

/// Arguments for screenshots.
extension AppModel {
    /// `--show <view>`: a view to show at launch (used by scripts/screenshot.sh).
    func presentLaunchViews() {
        let front = frontWindow
        let views: [String: () -> Void] = [
            "source": { front.document.mode = .source },
            "outline": { front.isInspectorPresented = true },
            "claude": { front.showChat() },
            "order": {
                front.draft.task = .order
                front.showChat()
            },
            "writing-tools": { front.askClaude() },
            "terminal": { front.terminal.show() },
            "quickopen": { self.isQuickOpenPresented = true },
            "find": { front.document.isFindPresented = true },
            "search": { self.search.isPresented = true },
            "commit": { self.commitRoot = self.currentRoot.map { CommitRoot(url: $0) } },
            "update": { self.updates.present(UpdateModel.sample) },
            "changes": { Task { await front.history.show(.current) } },
            "last-commit": {
                front.showHistory()
                Task {
                    await front.history.refresh()
                    await front.history.show(front.history.commits.first.map { .commit($0) })
                }
            },
            "history": { front.showHistory() },
            "about": { self.windows.about() },
            "settings": { self.windows.settings() },
            "worktrees": { self.isWorktreePickerPresented = true },
            "new-worktree": { self.requestNewWorktree() },
            "remove-worktree": {
                if let place = self.currentPlace { self.requestRemoval(of: place.worktree, in: place.folder) }
            },
            "folder": { self.currentRoot.map(self.showFolder) },
            "pull-request": { self.currentRoot.map(self.showPullRequestSheet) },
            "fetch": { self.fetchAll() },
            "bring": { self.requestBring() },
            "push": { self.currentRoot.map { root in _ = Task { await self.git.push(root) } } },
            "compare": {
                let trees = self.currentPlace.flatMap { self.library.worktrees[$0.folder.id] } ?? []
                if let other = trees.last(where: { $0.url.path != self.currentRoot?.path }) {
                    self.compare(with: other)
                }
            },
        ]
        let arguments = CommandLine.arguments
        for (flag, view) in zip(arguments, arguments.dropFirst()) where flag == "--show" { views[view]?() }
    }

    /// `--open <path>`: folders and files to open at launch (used by scripts/screenshot.sh).
    var launchURLs: [URL] {
        let arguments = CommandLine.arguments
        return arguments.indices.filter { arguments[$0] == "--open" && arguments.indices.contains($0 + 1) }
            .map { URL(fileURLWithPath: arguments[$0 + 1]) }
    }
}
