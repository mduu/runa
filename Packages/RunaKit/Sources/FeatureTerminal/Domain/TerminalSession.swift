import Foundation

/// One tab of the terminal panel: a shell (or a command followed by a shell) in a working directory.
public struct TerminalSession: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public let directory: URL
    /// Shell command run first (custom tools); `nil` starts an interactive shell.
    public let command: String?
    /// Exit code once the shell process has exited.
    public var exitCode: Int32?
    public var hasExited: Bool
    /// Claude Code runs here, or ran here. Runa remembers the tab for the next start.
    public var isClaude: Bool
    /// From before the last start: no process runs. The user can continue it (`claude --continue`).
    public var isRestored = false
    /// The program rang the bell while the tab was not in view (Claude Code waiting for input, say).
    public var needsAttention = false

    public init(
        id: UUID = UUID(), title: String, directory: URL, command: String? = nil, isClaude: Bool = false
    ) {
        self.id = id
        self.title = title
        self.directory = directory
        self.command = command
        self.isClaude = isClaude
        exitCode = nil
        hasExited = false
    }
}

/// What Runa remembers of a tab with Claude Code.
struct SavedClaudeSession: Codable, Equatable {
    let title: String
    let directory: URL
}
