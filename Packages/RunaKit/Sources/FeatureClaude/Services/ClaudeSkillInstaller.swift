import CryptoKit
import Foundation

/// The Claude Code skill `runa-show`: with it, a Claude Code session in any repository can show a folder or a
/// Markdown file in Runa through the `runa` command. Runa writes `~/.claude/skills/runa-show/SKILL.md` only when
/// the user installs or updates the skill.
public struct ClaudeSkillInstaller: Sendable {
    public enum Status: Equatable, Sendable {
        case notInstalled
        case installed
        /// An older skill, or one for a Runa at a different path. An update writes the current one.
        case outdated
    }

    public static let skillName = "runa-show"

    /// The `runa` command in the app bundle.
    public let command: URL
    private let skillsDirectory: URL

    public init(
        command: URL,
        skillsDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/skills")
    ) {
        self.command = command
        self.skillsDirectory = skillsDirectory
    }

    public var skillFile: URL { skillsDirectory.appending(path: "\(Self.skillName)/SKILL.md") }

    private var text: String { Self.skill(command: command.path) }

    public var status: Status {
        guard let installed = try? String(contentsOf: skillFile, encoding: .utf8) else { return .notInstalled }
        return installed == text ? .installed : .outdated
    }

    public func install() throws {
        try FileManager.default.createDirectory(
            at: skillFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: skillFile, options: .atomic)
    }

    public func uninstall() throws {
        let folder = skillFile.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    /// Identifies the skill that this Runa writes (the text with the path of the command).
    var fingerprint: String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Runa came with a different skill than the installed one: decides if Runa asks the user to update it.
/// Runa asks one time for each skill. Without an installed skill, it does not ask.
public struct ClaudeSkillUpdate: Sendable {
    static let askedKey = "claudeSkill.askedForUpdate"

    public let installer: ClaudeSkillInstaller
    // UserDefaults is thread-safe.
    private nonisolated(unsafe) let defaults: UserDefaults

    public init(installer: ClaudeSkillInstaller, defaults: UserDefaults = .standard) {
        self.installer = installer
        self.defaults = defaults
    }

    /// True one time for an installed skill that is out of date. Reads the file off the main actor.
    public func shouldAsk() async -> Bool {
        let fingerprint = installer.fingerprint
        guard defaults.string(forKey: Self.askedKey) != fingerprint else { return false }
        let installer = installer
        guard await Task.detached(operation: { installer.status }).value == .outdated else { return false }
        defaults.set(fingerprint, forKey: Self.askedKey)
        return true
    }
}
