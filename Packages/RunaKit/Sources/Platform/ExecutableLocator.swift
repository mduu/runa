import Foundation

/// Finds command line tools. A Mac app does not inherit the `PATH` of the user's shell, so the usual install
/// folders are searched too.
public enum ExecutableLocator {
    public static var searchDirectories: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let inherited = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let wellKnown = [
            "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "\(home)/bin", "/usr/bin", "/bin",
            "/usr/sbin", "/sbin",
        ]
        var seen = Set<String>()
        return (wellKnown + inherited).filter { seen.insert($0).inserted }
    }

    /// The inherited environment with an extended `PATH`, without the variables of a Claude Code session that
    /// Runa was started from.
    public static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment.filter { !isCallerSessionVariable($0.key) }
        environment["PATH"] = searchDirectories.joined(separator: ":")
        return environment
    }

    public static func isCallerSessionVariable(_ name: String) -> Bool {
        name == "CLAUDECODE" || name == "CLAUDE_PID" || name == "CLAUDE_EFFORT" || name.hasPrefix("CLAUDE_CODE_")
    }

    public static func locate(_ name: String) -> URL? {
        searchDirectories.lazy
            .map { URL(fileURLWithPath: $0).appending(path: name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
