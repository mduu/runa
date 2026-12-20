import FeatureClaude
import FeatureEditor
import FeatureGit
import FeatureWorktrees
import Foundation
import RunaCore

/// Claude: writing tools, questions and orders. Runa decides where an order works (specs/architecture.md §10.3).
extension AppModel {
    enum InspectorTab: Hashable { case outline, claude }

    /// An order that waits for the user's answer.
    struct OrderQuestion: Identifiable {
        let id = UUID()
        let doubt: ChangeTarget.Doubt
        let branch: String
        let document: String?
    }

    func wireClaude() {
        proposals.onUsage = { [weak self] in self?.chat.report($0) }
        chat.afterFileChange = { [weak self] root in
            await self?.document.checkDisk()
            await self?.library.refresh(root: root)
        }
        library.onStatus = { [weak self] root, changed in self?.chat.keepMarks(changed: changed, in: root) }
    }

    var claudeModel: String { defaults.string(forKey: AppSettings.claudeModel) ?? ClaudeModels.standard }

    // MARK: Writing tools

    func askClaude() {
        guard chat.isInstalled, !document.isReadOnly, let id = document.document,
            let part = document.selectionOrSection()
        else { return }
        proposals.present(ProposalSource(document: id.url, range: part.range, text: part.text))
    }

    func acceptProposal() {
        guard let (source, text) = proposals.accept(), document.document?.url == source.document else { return }
        Task {
            let part = DocumentSelection(range: source.range, text: source.text)
            if await !document.replace(part, with: text) {
                errorMessage = String(localized: "The document changed. Runa did not use the proposal.")
            }
        }
    }

    /// A proposal belongs to the text that it was made for.
    func dropStaleProposal() {
        guard let source = proposals.source else { return }
        let part = DocumentSelection(range: source.range, text: source.text)
        if document.document?.url != source.document || !document.holds(part) { proposals.dismiss() }
    }

    func commitDraft(for diff: String) async throws -> String {
        try await CommitMessageWriter().message(for: diff, model: claudeModel)
    }

    // MARK: Where an order goes

    var chatRepository: URL? { currentPlace?.folder.url ?? currentRoot }

    var changePreference: ChangeTargetPreference {
        get {
            guard let path = chatRepository?.path else { return .ask }
            return preferences[path] ?? .ask
        }
        set {
            guard let path = chatRepository?.path else { return }
            preferences[path] = newValue
            defaults.set(preferences.mapValues(\.rawValue), forKey: AppSettings.changeTargets)
        }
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
            otherFilesChanged: changes.contains { $0.path != open }, preference: changePreference)
    }

    private func defaultBranch(of folder: LibraryFolder) -> String {
        if let known = defaultBranches[folder.url.path] { return known }
        let names = library.worktrees[folder.id]?.compactMap(\.branch) ?? []
        return names.contains("main") ? "main" : "master"
    }

    func loadDefaultBranch() async {
        guard let folder = currentPlace?.folder else { return }
        if let name = await WorktreeService().defaultBranch(in: folder.url) {
            defaultBranches[folder.url.path] = name
        }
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
        commitRoot = CommitRoot(url: order.root, only: Set(order.changes.map(\.path)))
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

    /// The text from before the last order against the file now.
    func showChanges(of order: ChatMessage, path: String) {
        let before = chat.archive.original(of: path, order: order.id)
        let text = (try? Data(contentsOf: before)).flatMap(TextFile.init)?.text ?? ""
        comparison = Comparison(
            path: path, text: text, place: String(localized: "before the order"),
            other: order.root.appending(path: path), otherPlace: String(localized: "now"))
    }
}
