import FeatureGit
import Foundation
import RunaCore

/// The page of a repository or a worktree: the window shows it when no document is open.
extension AppModel {
    /// The working copy whose page the window shows.
    var openFolder: URL? { document.document == nil ? currentRoot : nil }

    /// Closes the document and shows the page. From now on, git, the terminal and Claude work there.
    func showFolder(_ root: URL) {
        Task {
            await document.close()
            // The user can have opened a file meanwhile.
            guard document.document == nil else { return }
            chosenRoot = root
            library.pinnedRoot = root
            if let place = library.location(of: root), let worktree = place.worktree {
                worktrees.markUsed(root)
                if library.currentRoot(of: place.folder).path != root.path {
                    await library.makeCurrent(worktree, in: place.folder)
                }
            }
            guard document.document == nil, chosenRoot == root else { return }
            terminal.defaultDirectory = root
            terminal.defaultTitle = locationTitle
            await loadDefaultBranch()
        }
    }

    /// Asks the servers of all repositories for new commits. No file changes.
    func fetchAll() {
        let roots = library.folders.filter { library.worktrees[$0.id]?.isEmpty == false }.map(library.currentRoot(of:))
        Task {
            await git.fetchAll(roots)
            await library.refreshAll()
            findFinishedWorktrees(isRequested: true)
        }
    }
}
