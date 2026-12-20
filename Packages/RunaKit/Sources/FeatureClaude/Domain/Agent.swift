import Foundation

/// What Claude may do in a run (specs/architecture.md §11.2).
public enum AgentTask: String, Codable, Sendable {
    /// Text in, text out. No tools.
    case text
    /// Reads in the worktree.
    case question
    /// Reads in the worktree, and edits or creates Markdown files in it.
    case order
}

public struct AgentRequest: Sendable {
    public var task: AgentTask
    public var prompt: String
    public var systemPrompt: String
    public var directory: URL
    public var model: String
    /// Continues an earlier run in the same folder.
    public var sessionID: String?
    /// The name of the one file in `directory` that an order can change. `nil`: every Markdown file.
    public var onlyFile: String?

    public init(
        task: AgentTask, prompt: String, systemPrompt: String, directory: URL, model: String, sessionID: String? = nil,
        onlyFile: String? = nil
    ) {
        self.task = task
        self.prompt = prompt
        self.systemPrompt = systemPrompt
        self.directory = directory
        self.model = model
        self.sessionID = sessionID
        self.onlyFile = onlyFile
    }
}

/// What Claude does now, for one line in the chat.
public struct AgentActivity: Equatable, Sendable {
    public enum Kind: Sendable { case reading, writing, searching, other }
    public let kind: Kind
    public let path: String?
}

public enum AgentEvent: Equatable, Sendable {
    case started(sessionID: String)
    case text(String)
    /// A new block of text begins.
    case textBreak
    case activity(AgentActivity)
    /// Claude wrote a file. `before` is the text from before as the CLI read it, `nil` for a new file.
    case wroteFile(path: String, before: String?)
    case usage(ClaudeUsage)
    case finished(text: String, isError: Bool)
}

public enum AgentError: LocalizedError, Equatable {
    case notInstalled
    /// The installed version misses options that keep a run in its limits.
    case tooOld(missing: [String])
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .notInstalled: String(localized: "Claude Code is not installed.")
        case .tooOld(let missing):
            String(localized: "Update Claude Code. This version does not know \(missing.joined(separator: ", ")).")
        case .failed(let message): message
        }
    }
}

/// A coding agent. Only its adapter knows the product behind it.
public protocol AgentProvider: Sendable {
    var isInstalled: Bool { get }
    func run(_ request: AgentRequest) -> AsyncThrowingStream<AgentEvent, any Error>
}
