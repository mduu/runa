import Foundation

/// Result of a finished child process.
public struct ProcessResult: Sendable {
    public let exitCode: Int32
    public let standardOutput: String
    public let standardError: String

    public init(exitCode: Int32, standardOutput: String, standardError: String) {
        self.exitCode = exitCode
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

/// Runs external tools. Arguments are always an array, never an interpolated shell string.
public protocol ProcessRunning: Sendable {
    /// `environment` is added to the inherited environment.
    func run(
        _ executable: URL, arguments: [String], workingDirectory: URL?, environment: [String: String]
    ) async throws -> ProcessResult
}

/// A child process that ended with an error.
public struct ProcessFailure: LocalizedError, Equatable {
    public let exitCode: Int32
    public let message: String

    public init(exitCode: Int32, message: String) {
        self.exitCode = exitCode
        self.message = message
    }

    public var errorDescription: String? {
        message.isEmpty ? String(localized: "The process ended with the code \(Int(exitCode)).") : message
    }
}

/// Runs an external tool and reads its output line by line while it runs. Ending the stream stops the process.
public protocol ProcessStreaming: Sendable {
    /// `removing`: variables that the child must not inherit.
    func lines(
        _ executable: URL, arguments: [String], workingDirectory: URL, removing: Set<String>, input: Data
    ) -> AsyncThrowingStream<String, any Error>
}
