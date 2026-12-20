import Foundation
import Observation
import Platform

/// The chat with Claude: questions and orders, one run at a time (specs/architecture.md §11.4).
@MainActor
@Observable
public final class ChatModel {
    public private(set) var chats: [String: Chat]
    /// The repository and the folder of the run that goes on now.
    public private(set) var running: (repository: String, root: URL)?
    public private(set) var activity: AgentActivity?
    /// Files that Claude changed and the user did not accept or commit yet, by worktree.
    public private(set) var marked: [String: Set<String>]

    @ObservationIgnored public var afterFileChange: (URL) async -> Void = { _ in }
    /// The limits that each run reports.
    @ObservationIgnored public let usage: ClaudeUsageModel
    @ObservationIgnored private let provider: any AgentProvider
    @ObservationIgnored public let archive: OrderArchive
    @ObservationIgnored private let store: JSONStore<Saved>
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Removes the copies of orders that are gone. A new order waits for it, so that its own copies stay.
    @ObservationIgnored private var tidying: Task<Void, Never>?

    private struct Saved: Codable, Sendable {
        var chats: [String: Chat]
        var marked: [String: Set<String>]
    }

    /// Everything a message needs.
    public struct Request: Sendable {
        public var text: String
        public var task: AgentTask
        public var repository: URL
        public var root: URL
        /// The Markdown files of the worktree, for the undo of an order.
        public var paths: [String]
        public var context: ChatContext
        public var model: String
        public var language: String
        /// The chat is about one file outside the user's folders: an order can change only this file.
        public var onlyFile: String?

        public init(
            text: String, task: AgentTask, repository: URL, root: URL, paths: [String], context: ChatContext,
            model: String, language: String, onlyFile: String? = nil
        ) {
            self.text = text
            self.task = task
            self.repository = repository
            self.root = root
            self.paths = paths
            self.context = context
            self.model = model
            self.language = language
            self.onlyFile = onlyFile
        }
    }

    public init(
        provider: any AgentProvider = ClaudeCodeProvider(), archive: OrderArchive = OrderArchive(),
        directory: URL = AppSupport.directory
    ) {
        self.provider = provider
        usage = ClaudeUsageModel(provider: provider, directory: directory)
        self.archive = archive
        store = JSONStore(name: "chats.json", directory: directory)
        let saved = store.load()
        chats = saved?.chats ?? [:]
        marked = saved?.marked ?? [:]
        tidyArchive()
    }

    public var isInstalled: Bool { provider.isInstalled }

    public func messages(of repository: URL) -> [ChatMessage] { chats[repository.path]?.messages ?? [] }

    public func isMarked(_ path: String, in root: URL) -> Bool { marked[root.path]?.contains(path) == true }

    // MARK: Send

    public func send(_ request: Request) {
        guard running == nil else { return }
        let key = request.repository.path
        var chat = chats[key] ?? Chat()
        let session = chat.sessions[request.root.path]
        let prompt = request.context.prompt(
            for: request.text,
            rules: Prompts.rules(for: request.task, language: request.language, onlyFile: request.onlyFile),
            history: session == nil ? chat.transcript() : nil)
        chat.messages.append(ChatMessage(role: .user, task: request.task, text: request.text, root: request.root))
        let answer = ChatMessage(role: .claude, task: request.task, root: request.root)
        chat.messages.append(answer)
        chats[key] = chat
        running = (key, request.root)
        let agentRequest = AgentRequest(
            task: request.task, prompt: prompt,
            systemPrompt: request.onlyFile == nil ? Prompts.chat : Prompts.singleFile,
            directory: request.root, model: request.model, sessionID: session, onlyFile: request.onlyFile)
        task = Task {
            await run(agentRequest, answer: answer.id, request: request)
            running = nil
            activity = nil
            task = nil
            save()
        }
    }

    /// Ends the run. What Claude wrote so far stays and is marked.
    public func stop() { task?.cancel() }

    /// Stops and waits until everything is saved, before the app quits.
    public func end() async {
        stop()
        await wait()
    }

    func wait() async { await task?.value }

    private func run(_ agentRequest: AgentRequest, answer: UUID, request: Request) async {
        let key = request.repository.path
        do {
            if request.task == .order {
                await tidying?.value
                try await archive.begin(answer, root: request.root, paths: request.paths)
            }
            for try await event in provider.run(agentRequest) {
                await handle(event, answer: answer, key: key, root: request.root)
            }
            try Task.checkCancellation()
        } catch {
            let isStopped = Task.isCancelled || error is CancellationError
            update(answer, key) {
                $0.problem = isStopped ? String(localized: "Stopped") : error.localizedDescription
            }
            // A session that the CLI does not find anymore must not block the chat.
            if !isStopped { chats[key]?.sessions[request.root.path] = nil }
        }
        if request.task == .order {
            await archive.trim(answer, to: message(answer, key)?.changes ?? [])
            await afterFileChange(request.root)
        }
    }

    private func handle(_ event: AgentEvent, answer: UUID, key: String, root: URL) async {
        switch event {
        case .started(let id): chats[key]?.sessions[root.path] = id
        case .text(let text): update(answer, key) { $0.text += text }
        case .textBreak: update(answer, key) { if !$0.text.isEmpty { $0.text += "\n\n" } }
        case .activity(let current): activity = current
        case .usage(let newer): usage.report(newer)
        case .wroteFile(let path, let before):
            let known = message(answer, key)?.changes ?? []
            let changes = await archive.record(path, before: before, in: known, order: answer, root: root)
            update(answer, key) { $0.changes = changes }
            marked[root.path, default: []].formUnion(changes.map(\.path))
            save()
        case .finished(let text, let isError):
            update(answer, key) { message in
                if isError { message.problem = text } else if message.text.isEmpty { message.text = text }
            }
        }
    }

    // MARK: After an order

    public func undo(_ id: UUID, repository: URL) async {
        let key = repository.path
        guard running == nil, let order = message(id, key), !order.isUndone, !order.changes.isEmpty else { return }
        let kept = await archive.undo(order.changes, order: id, root: order.root)
        update(id, key) {
            $0.isUndone = true
            $0.keptPaths = kept
        }
        accept(order.changes.map(\.path).filter { !kept.contains($0) }, in: order.root)
        await afterFileChange(order.root)
    }

    /// The last order that changed the file and can still be undone.
    public func lastOrder(for path: String, in root: URL) -> ChatMessage? {
        chats.values.flatMap(\.messages).last { message in
            message.root.path == root.path && !message.isUndone && message.changes.contains { $0.path == path }
        }
    }

    /// The user looked at the files: the mark goes.
    public func accept(_ paths: [String], in root: URL) {
        guard let current = marked[root.path] else { return }
        let left = current.subtracting(paths)
        guard left != current else { return }
        marked[root.path] = left.isEmpty ? nil : left
        save()
    }

    /// Files went to a different working copy. What Claude wrote keeps its mark there.
    public func copyMarks(of paths: [String], from source: URL, to target: URL) {
        let found = (marked[source.path] ?? []).intersection(paths)
        guard !found.isEmpty else { return }
        marked[target.path, default: []].formUnion(found)
        save()
    }

    /// Takes the mark from files that are committed or put back. `changed`: the files that git reports as changed.
    public func keepMarks(changed: Set<String>, in root: URL) {
        guard running?.root.path != root.path, let current = marked[root.path] else { return }
        accept(current.filter { !changed.contains($0) }, in: root)
    }

    /// Starts over. The undo of earlier orders goes with the chat.
    public func clear(_ repository: URL) {
        guard running?.repository != repository.path else { return }
        chats[repository.path] = nil
        save()
        tidyArchive()
    }

    private func tidyArchive() {
        let known = Set(chats.values.flatMap(\.messages).map(\.id))
        let previous = tidying
        tidying = Task { [archive] in
            await previous?.value
            await archive.keepOnly(known)
        }
    }

    // MARK: Storage

    private func message(_ id: UUID, _ key: String) -> ChatMessage? { chats[key]?.messages.last { $0.id == id } }

    private func update(_ id: UUID, _ key: String, _ change: (inout ChatMessage) -> Void) {
        guard let index = chats[key]?.messages.lastIndex(where: { $0.id == id }) else { return }
        chats[key]?.messages[index].apply(change)
    }

    private func save() {
        do {
            try store.save(Saved(chats: chats, marked: marked))
        } catch {
            RunaLog.logger("claude").error("Saving failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
