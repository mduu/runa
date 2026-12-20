import Foundation

public enum GitError: LocalizedError, Equatable, Sendable {
    case notInstalled
    /// git's own message.
    case failed(message: String)

    public var errorDescription: String? {
        switch self {
        case .notInstalled: String(localized: "Git is not installed.")
        case .failed(let message): message
        }
    }
}

/// Runs the user's `git` (see specs/architecture.md §9).
public struct GitRunner: Sendable {
    private let runner: any ProcessRunning

    public init(runner: any ProcessRunning = SystemProcessRunner()) {
        self.runner = runner
    }

    /// A call that only reads. It takes no lock, so it never disturbs an agent that runs git at the same time.
    @discardableResult
    public func read(_ arguments: [String], in directory: URL) async throws -> String {
        try await run(arguments, in: directory, environment: ["GIT_OPTIONAL_LOCKS": "0"])
    }

    /// A call that changes something.
    @discardableResult
    public func write(_ arguments: [String], in directory: URL, environment: [String: String] = [:]) async throws
        -> String
    {
        // No editor can open from here: a rebase keeps the messages it has.
        try await run(arguments, in: directory, environment: environment.merging(["GIT_EDITOR": "true"]) { $1 })
    }

    private func run(_ arguments: [String], in directory: URL, environment: [String: String]) async throws -> String {
        guard let git = ExecutableLocator.locate("git") else { throw GitError.notInstalled }
        let variables = environment.merging(["GIT_TERMINAL_PROMPT": "0"]) { $1 }
        let result = try await runner.run(
            git, arguments: arguments, workingDirectory: directory, environment: variables)
        guard result.exitCode == 0 else {
            let parts = [result.standardError, result.standardOutput]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            throw GitError.failed(message: parts.joined(separator: "\n"))
        }
        return result.standardOutput
    }
}
