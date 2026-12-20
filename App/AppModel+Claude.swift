import FeatureClaude
import FeatureEditor
import FeatureGit
import FeatureWorktrees
import Foundation
import RunaCore
import SwiftUI

/// Claude: writing tools, questions and orders. Runa decides where an order works (specs/architecture.md §10.3).
extension AppModel {
    /// An order that waits for the user's answer.
    struct OrderQuestion: Identifiable {
        let id = UUID()
        let doubt: ChangeTarget.Doubt
        let branch: String
        let document: String?
    }

    func wireClaude() {
        proposals.onUsage = { [weak self] in self?.chat.usage.report($0) }
        chat.afterFileChange = { [weak self] root in
            await self?.checkAllDisks()
            await self?.library.refresh(root: root)
        }
        library.onStatus = { [weak self] root, changed in self?.chat.keepMarks(changed: changed, in: root) }
    }

    func commitDraft(for diff: String) async throws -> String {
        try await CommitMessageWriter().message(for: diff, model: writingModel)
    }

    // MARK: Where an order goes

    var chatRepository: URL? { currentPlace?.folder.url ?? currentRoot }

    var changePreference: ChangeTargetPreference {
        get {
            guard let path = chatRepository?.path else { return .ask }
            return preferences[path] ?? .ask
        }
        set {
            if let url = chatRepository { setChangePreference(newValue, of: url) }
        }
    }

    func changePreference(of repository: URL) -> Binding<ChangeTargetPreference> {
        Binding(
            get: { self.preferences[repository.path] ?? .ask },
            set: { self.setChangePreference($0, of: repository) })
    }

    private func setChangePreference(_ preference: ChangeTargetPreference, of repository: URL) {
        preferences[repository.path] = preference
        defaults.set(preferences.mapValues(\.rawValue), forKey: AppSettings.changeTargets)
    }

    static func loadPreferences(_ defaults: UserDefaults) -> [String: ChangeTargetPreference] {
        (defaults.dictionary(forKey: AppSettings.changeTargets) as? [String: String] ?? [:])
            .compactMapValues(ChangeTargetPreference.init(rawValue:))
    }

    /// Runa's decision, or the user's choice for the next order.
    var orderTarget: ChangeTarget { orderChoice ?? ChangeTargetPolicy.decide(orderSituation) }

    private var orderSituation: ChangeSituation {
        guard let place = currentPlace else { return ChangeSituation(origin: .order, place: .plainFolder) }
        let changes = currentStatus?.changes ?? []
        let open = document.document?.path
        let kind: ChangeSituation.Place =
            if !place.worktree.isMain {
                .linkedWorktree
            } else if let branch = place.worktree.branch {
                branch == defaultBranch(of: place.folder) ? .defaultBranch : .featureBranch
            } else {
                .detached
            }
        return ChangeSituation(
            origin: .order, place: kind, hasSession: hasSession(in: place.worktree.url),
            concernedFilesChanged: changes.contains { $0.path == open },
            otherFilesChanged: changes.contains { $0.path != open }, preference: changePreference,
            isProtected: isProtected(place.folder))
    }

    func defaultBranch(of folder: LibraryFolder) -> String {
        if let known = defaultBranches[folder.url.path] { return known }
        let names = library.worktrees[folder.id]?.compactMap(\.branch) ?? []
        return names.contains("main") ? "main" : "master"
    }

    func loadDefaultBranch() async {
        guard let folder = currentPlace?.folder else { return }
        await loadBranchFacts(of: folder)
    }

    /// The default branch, and if changes come to it through pull requests. Read once for each start of Runa.
    func loadBranchFacts(of folder: LibraryFolder) async {
        let path = folder.url.path
        guard pullRequestRepositories[path] == nil else { return }
        let service = WorktreeService()
        if let name = await service.defaultBranch(in: folder.url) { defaultBranches[path] = name }
        pullRequestRepositories[path] = await service.usesPullRequests(in: folder.url)
    }

    // MARK: Send

    func sendChat() {
        guard draft.task == .order else {
            run(.here)
            return
        }
        if case .ask(let doubt) = orderTarget {
            orderQuestion = OrderQuestion(
                doubt: doubt, branch: currentPlace?.worktree.displayName ?? "", document: document.document?.name)
        } else {
            run(orderTarget)
        }
    }

    func answer(_ target: ChangeTarget, remember: Bool) {
        if remember { changePreference = target == .here ? .alwaysHere : .alwaysWorktree }
        run(target)
    }

    private func run(_ target: ChangeTarget) {
        guard chat.running == nil, !isPreparingOrder, let repository = chatRepository else { return }
        isPreparingOrder = true
        Task {
            defer { isPreparingOrder = false }
            // Claude reads the files on disk.
            await document.flush()
            guard let start = currentRoot, !document.unsavedDocuments.contains(where: { $0.root == start }) else {
                errorMessage = String(
                    localized: "The document has text that is not saved. Decide in the document first.")
                return
            }
            if target == .newWorktree {
                guard let record = await worktrees.create(for: draft.text, from: start, repository: repository),
                    let place = library.location(of: record.url), let worktree = place.worktree
                else { return }
                await activate(worktree, in: place.folder)
            }
            guard let root = target == .newWorktree ? currentPlace?.worktree.url : start else { return }
            let open = document.document.flatMap { $0.root.path == root.path ? $0.path : nil }
            chat.send(
                ChatModel.Request(
                    text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines), task: draft.task,
                    repository: repository, root: root, paths: library.roots[root.path]?.paths ?? [],
                    context: ChatContext(
                        documentPath: draft.includesDocument ? open : nil, selection: draft.selection),
                    model: claudeModel, language: defaults.string(forKey: AppSettings.claudeLanguage) ?? ""))
            draft.text = ""
            draft.selection = nil
            orderChoice = nil
        }
    }

    // MARK: After an order

    func review(_ order: ChatMessage) {
        requestCommit(CommitRoot(url: order.root, only: Set(order.changes.map(\.path))))
    }

    func undo(_ order: ChatMessage) {
        guard let repository = chatRepository else { return }
        Task {
            await document.flush()
            await chat.undo(order.id, repository: repository)
        }
    }

    func discardWorktree(of order: ChatMessage) -> (() -> Void)? {
        guard worktrees.record(for: order.root) != nil, let place = library.location(of: order.root),
            let worktree = place.worktree
        else { return nil }
        return { self.requestRemoval(of: worktree, in: place.folder) }
    }
}
