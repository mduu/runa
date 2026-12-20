import FeatureGit
import FeatureWorktrees
import Foundation
import RunaCore
import SwiftUI

/// A default branch that takes no direct changes: they go to a branch of their own (specs/architecture.md §10.6).
extension AppModel {
    /// Runa asks before it makes a worktree.
    struct ProtectedQuestion: Identifiable {
        enum Kind {
            case edit(file: String)
            case newFile(file: String)
            /// Files that are not committed.
            case commit(files: [String])
            /// Commits that the server refused, with its message.
            case push(message: String)
        }

        let id = UUID()
        let branch: String
        let kind: Kind
        /// A name for the worktree.
        let suggestion: String
        /// The worktree that the user chose last for this repository.
        var existing: WorktreeRecord?
    }

    enum ProtectedAnswer {
        case branch(String)
        case existing(WorktreeRecord)
        case stay, cancel
    }

    /// One question at a time. While Runa quits, nobody is asked: the text stays where it is.
    private func ask(_ question: ProtectedQuestion) async -> ProtectedAnswer {
        guard protectedQuestion == nil, !isQuitting else { return .cancel }
        return await withCheckedContinuation { continuation in
            protectedAnswer = continuation
            protectedQuestion = question
        }
    }

    func answerProtected(_ answer: ProtectedAnswer) {
        let waiting = protectedAnswer
        protectedAnswer = nil
        protectedQuestion = nil
        waiting?.resume(returning: answer)
    }

    /// Saving must not wait for an answer now.
    func prepareToQuit() {
        isQuitting = true
        answerProtected(.cancel)
    }

    // MARK: Is the branch protected?

    func isProtected(_ folder: LibraryFolder) -> Bool {
        let path = folder.url.path
        return switch mainRules[path] ?? .automatic {
        case .protected: true
        case .open: false
        case .automatic: refusingRepositories.contains(path) || pullRequestRepositories[path] == true
        }
    }

    func mainRule(of repository: URL) -> Binding<MainBranchRule> {
        Binding(
            get: { self.mainRules[repository.path] ?? .automatic },
            set: { rule in
                self.mainRules[repository.path] = rule
                // A new choice also ends what Runa learned.
                if rule != .protected { self.refusingRepositories.remove(repository.path) }
                self.saveMainRules()
            })
    }

    private func saveMainRules() {
        defaults.set(mainRules.mapValues(\.rawValue), forKey: AppSettings.mainBranchRules)
        defaults.set(refusingRepositories.sorted(), forKey: AppSettings.refusingRepositories)
    }

    static func loadMainRules(_ defaults: UserDefaults) -> [String: MainBranchRule] {
        (defaults.dictionary(forKey: AppSettings.mainBranchRules) as? [String: String] ?? [:])
            .compactMapValues(MainBranchRule.init(rawValue:))
    }

    /// The main working copy at `root`, if it stands on a protected default branch.
    private func protectedPlace(_ root: URL) async -> (folder: LibraryFolder, branch: String)? {
        guard let place = library.location(of: root), let worktree = place.worktree, worktree.isMain,
            let branch = worktree.branch
        else { return nil }
        await loadBranchFacts(of: place.folder)
        guard branch == defaultBranch(of: place.folder), isProtected(place.folder) else { return nil }
        return (place.folder, branch)
    }

    // MARK: Typing

    func wireProtected() {
        document.relocate = { [weak self] in await self?.newPlace(for: $0) }
        document.didRelocate = { [weak self] id in
            Task {
                // The user can have opened a different document by now.
                guard let self, self.document.document == id else { return }
                await self.show(id)
            }
        }
        git.onRefusedPush = { [weak self] root, message in
            Task { await self?.pushWasRefused(root, message) }
        }
    }

    /// Where the first change of a document goes. `nil`: it stays.
    private func newPlace(for id: DocumentID) async -> DocumentID? {
        guard let place = await protectedPlace(id.root) else { return nil }
        // The text in the file is not the text of the last commit: a new worktree would not have it.
        let situation = ChangeSituation(
            origin: .typing, place: .defaultBranch,
            concernedFilesChanged: !(await worktrees.isCommitted(id.path, in: id.root)), isProtected: true)
        guard ChangeTargetPolicy.decide(situation) == .newWorktree,
            // Without a window, nobody can answer.
            document.window?.isVisible == true,
            let tree = await editingWorktree(.edit(file: id.path), id.name, from: id.root, at: place)
        else { return nil }
        let new = DocumentID(root: tree, path: id.path)
        let isSame = await Task.detached {
            guard let old = try? Data(contentsOf: id.url) else { return false }
            return old == (try? Data(contentsOf: new.url))
        }.value
        return isSame ? new : nil
    }

    /// The worktree that the user chooses for a change. `nil`: the change stays on the default branch.
    private func editingWorktree(
        _ kind: ProtectedQuestion.Kind, _ file: String, from root: URL,
        at place: (folder: LibraryFolder, branch: String)
    ) async -> URL? {
        let repository = place.folder.url
        guard !stayingRepositories.contains(repository.path) else { return nil }
        let last = editingWorktrees[repository.path].flatMap { worktrees.record(for: $0) }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        let question = ProtectedQuestion(
            branch: place.branch, kind: kind, suggestion: Self.suggestion(for: file), existing: last)
        switch await ask(question) {
        case .branch(let name):
            guard let record = await worktrees.create(for: name, from: root, repository: repository) else { return nil }
            editingWorktrees[repository.path] = record.url
            return record.url
        case .existing(let record): return record.url
        case .stay, .cancel:
            if !isQuitting { stayingRepositories.insert(repository.path) }
            return nil
        }
    }

    private static func suggestion(for path: String) -> String {
        "edit " + ((path as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    /// Where a new file goes.
    func rootForNewFile(_ name: String, in root: URL) async -> URL {
        guard let place = await protectedPlace(root) else { return root }
        return await editingWorktree(.newFile(file: name), name, from: root, at: place) ?? root
    }

    // MARK: Commit and push

    /// Opens the commit sheet, or asks first if the branch takes no commits.
    func requestCommit(_ request: CommitRoot) {
        Task {
            // Saving can move the open document to a worktree.
            let wasOpen = document.document?.root == request.url
            await document.flush()
            var request = request
            if wasOpen, let root = document.document?.root { request = CommitRoot(url: root, only: request.only) }
            if let place = await protectedPlace(request.url) {
                await library.refresh(root: request.url)
                let changes = library.roots[request.url.path]?.status?.changes ?? []
                let files = changes.filter { $0.isMarkdown && $0.state != .conflicted }
                    .flatMap { [$0.path] + [$0.originalPath].compactMap(\.self) }
                if !files.isEmpty {
                    let question = ProtectedQuestion(
                        branch: place.branch, kind: .commit(files: files), suggestion: Self.suggestion(for: files[0]))
                    switch await ask(question) {
                    case .branch(let name):
                        await move(files, to: name, from: request, in: place.folder)
                        return
                    case .stay: break
                    case .cancel, .existing: return
                    }
                }
            }
            commitRoot = request
        }
    }

    private func pushWasRefused(_ root: URL, _ message: String) async {
        guard let place = library.location(of: root), let worktree = place.worktree, worktree.isMain,
            let branch = worktree.branch
        else {
            git.errorMessage = message
            return
        }
        await loadBranchFacts(of: place.folder)
        if branch == defaultBranch(of: place.folder) {
            refusingRepositories.insert(place.folder.url.path)
            saveMainRules()
        }
        let question = ProtectedQuestion(
            branch: branch, kind: .push(message: message),
            suggestion: await worktrees.lastSubject(in: root) ?? branch)
        guard case .branch(let name) = await ask(question), await isSaved(root),
            let record = await worktrees.moveCommits(for: name, from: root, repository: place.folder.url),
            await enter(record)
        else { return }
        await git.push(record.url, isDecided: true)
    }

    /// The user said yes: the files leave the main working copy.
    private func move(_ files: [String], to name: String, from request: CommitRoot, in folder: LibraryFolder) async {
        guard await isSaved(request.url),
            let record = await worktrees.moveChanges(files, for: name, from: request.url, repository: folder.url)
        else { return }
        chat.copyMarks(of: files, from: request.url, to: record.url)
        guard await enter(record) else { return }
        commitRoot = CommitRoot(url: record.url, only: request.only)
    }

    private func isSaved(_ root: URL) async -> Bool {
        await flushAll()
        guard openDocuments.flatMap(\.unsavedDocuments).contains(where: { $0.root.path == root.path }) else {
            return true
        }
        errorMessage = String(localized: "The document has text that is not saved. Decide in the document first.")
        return false
    }

    /// Shows the new worktree. `false` if a step before it failed: the message about it comes first.
    private func enter(_ record: WorktreeRecord) async -> Bool {
        guard let place = library.location(of: record.url), let worktree = place.worktree else { return false }
        await document.checkDisk()
        await activate(worktree, in: place.folder)
        return worktrees.errorMessage == nil
    }

    // MARK: Pull request

    /// The page for a pull request, when the branch of the open worktree is on the server.
    func pullRequestPage() async -> URL? {
        guard let place = currentPlace, !place.worktree.isMain, let branch = place.worktree.branch,
            let status = currentStatus, status.upstream != nil, status.ahead == 0,
            let page = await git.webPage(of: place.worktree.url)
        else { return nil }
        return RemotePage.pullRequest(on: page, from: branch, to: defaultBranch(of: place.folder))
    }
}

struct ProtectedQuestions: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        let question = Binding(
            get: { model.protectedQuestion }, set: { if $0 == nil { model.answerProtected(.cancel) } })
        content.sheet(item: question) { question in
            ProtectedBranchSheet(
                question: question, preview: model.worktrees.branchPreview, answer: model.answerProtected)
        }
    }
}

struct MainBranchRuleOptions: View {
    var body: some View {
        Text("Runa Decides").tag(MainBranchRule.automatic)
        Text("Only Through a Branch").tag(MainBranchRule.protected)
        Text("Allowed").tag(MainBranchRule.open)
    }
}
