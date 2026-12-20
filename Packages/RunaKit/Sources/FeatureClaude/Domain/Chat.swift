import Foundation

/// One turn of a chat.
public struct ChatMessage: Codable, Identifiable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable { case user, claude }

    public let id: UUID
    public let role: Role
    public let task: AgentTask
    public var text: String
    /// The worktree that the turn worked in.
    public let root: URL
    public var changes: [OrderChange]
    /// Why the run ended early.
    public var problem: String?
    public var isUndone: Bool
    /// After an undo: files that changed since the order and stayed.
    public var keptPaths: [String]

    init(id: UUID = UUID(), role: Role, task: AgentTask, text: String = "", root: URL) {
        self.id = id
        self.role = role
        self.task = task
        self.text = text
        self.root = root
        changes = []
        isUndone = false
        keptPaths = []
    }
}

/// The conversation about one repository.
public struct Chat: Codable, Equatable, Sendable {
    public var messages: [ChatMessage] = []
    /// The CLI keeps its sessions per folder.
    var sessions: [String: String] = [:]

    public init() {}

    /// The last turns as text, for a run in a folder that has no session yet.
    func transcript(limit: Int = 20_000) -> String? {
        var result: [String] = []
        var length = 0
        for message in messages.reversed() where !message.text.isEmpty {
            let line = (message.role == .user ? "User: " : "You: ") + message.text
            length += line.count
            if length > limit { break }
            result.insert(line, at: 0)
        }
        return result.isEmpty ? nil : result.joined(separator: "\n\n")
    }
}

extension ChatMessage {
    mutating func apply(_ change: (inout ChatMessage) -> Void) { change(&self) }
}
