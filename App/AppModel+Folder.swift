import FeatureGit
import Foundation
import RunaCore

/// The page of a repository or a worktree: the window shows it when no document is open.
extension AppModel {
    /// A name to ask for: a new file or a rename.
    enum FileRequest: Identifiable {
        case create(root: URL, directory: String)
        case rename(DocumentID)

        var id: String {
            switch self {
            case .create(let root, let directory): "create:\(root.path)/\(directory)"
            case .rename(let document): "rename:\(document.url.path)"
            }
        }
    }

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

    /// The main working copies: what they fetch, all worktrees have.
    var repositories: [URL] {
        library.folders.filter { library.worktrees[$0.id]?.isEmpty == false }.map(\.url)
    }

    /// Asks the servers of all repositories for new commits. No file changes.
    func fetchAll() {
        lastAutoFetch = .now
        Task {
            await git.fetchAll(repositories)
            await library.refreshAll()
            findFinishedWorktrees(isRequested: true)
        }
    }

    /// Asks the servers now and then, while Runa is in front (specs/architecture.md §9). `false`: stops it.
    func setAutoFetch(_ isOn: Bool) {
        autoFetch?.cancel()
        autoFetch = nil
        // `bool` also reads an argument of the command line. Without a value, it is on.
        let isAllowed =
            defaults.object(forKey: AppSettings.autoFetch) == nil || defaults.bool(forKey: AppSettings.autoFetch)
        guard isOn, isLibraryStarted, isAllowed else { return }
        autoFetch = Task {
            while !Task.isCancelled {
                let delay = AutoFetch.delay(last: lastAutoFetch, now: .now)
                if delay > 0 {
                    try? await Task.sleep(for: .seconds(delay), tolerance: .seconds(30))
                    continue
                }
                lastAutoFetch = .now
                // Runa can go to the back now. That ends the wait for the next time, not this look.
                await Task {
                    await git.fetchQuietly(repositories)
                    await library.refreshAll()
                    lastLookCount += 1
                    // Runa can stay in front for days: the servers can have merged or deleted a branch meanwhile.
                    findFinishedWorktrees(isRequested: true)
                }.value
            }
        }
    }
}
