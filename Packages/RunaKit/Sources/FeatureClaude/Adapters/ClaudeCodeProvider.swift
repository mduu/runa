import Foundation
import Platform

/// Runs the user's Claude Code CLI with its own login (specs/architecture.md §11.1). The limits of a run are options
/// of the CLI, checked in milestone M1c.
public struct ClaudeCodeProvider: AgentProvider {
    private let runner: any ProcessRunning & ProcessStreaming
    private let executable: @Sendable () -> URL?
    private let options = OptionCache()

    public init(
        runner: any ProcessRunning & ProcessStreaming = SystemProcessRunner(),
        executable: @escaping @Sendable () -> URL? = { ExecutableLocator.locate("claude") }
    ) {
        self.runner = runner
        self.executable = executable
    }

    public var isInstalled: Bool { executable() != nil }

    /// Without these, a run has no safe limits: Runa refuses to start it.
    static let requiredOptions = [
        "--restricted", "--strict-mcp-config", "--tools", "--allowedTools", "--permission-mode", "--output-format",
        "--include-partial-messages", "--append-system-prompt",
    ]
    private static let keyVariables: Set<String> = ["ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN"]

    public func run(_ request: AgentRequest) -> AsyncThrowingStream<AgentEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(request) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ request: AgentRequest, yield: (AgentEvent) -> Void) async throws {
        guard let claude = executable() else { throw AgentError.notInstalled }
        let known = try await options.value(of: claude, runner: runner)
        let missing = Self.requiredOptions.filter { !known.contains($0) }
        guard missing.isEmpty else { throw AgentError.tooOld(missing: missing) }
        var isFinished = false
        do {
            let lines = runner.lines(
                claude, arguments: Self.arguments(for: request, options: known), workingDirectory: request.directory,
                removing: Self.keyVariables, input: Data(request.prompt.utf8))
            for try await line in lines {
                for event in ClaudeStreamParser.events(in: line) {
                    if case .finished = event { isFinished = true }
                    yield(event)
                }
            }
        } catch let failure as ProcessFailure {
            // After a result, the exit code says nothing new.
            if !isFinished { throw AgentError.failed(failure.localizedDescription) }
        }
        try Task.checkCancellation()
        if !isFinished { throw AgentError.failed(String(localized: "Claude Code ended without an answer.")) }
    }

    static func arguments(for request: AgentRequest, options: Set<String>) -> [String] {
        var arguments = [
            "--print", "--output-format", "stream-json", "--verbose", "--include-partial-messages", "--model",
            request.model, "--append-system-prompt", request.systemPrompt, "--restricted", "--strict-mcp-config",
            "--permission-mode", "dontAsk",
        ]
        for option in ["--disable-slash-commands", "--no-chrome"] where options.contains(option) {
            arguments.append(option)
        }
        if options.contains("--permission-prompts") { arguments += ["--permission-prompts", "none"] }
        switch request.task {
        case .text: arguments += ["--tools", ""]
        // Outside the user's folders, Claude does not search the place where the file lies.
        case .question: arguments += ["--tools", request.onlyFile == nil ? "Read,Grep,Glob" : "Read"]
        case .order:
            if let file = request.onlyFile {
                arguments += [
                    "--tools", "Read,Edit,Write", "--allowedTools", "Read(./**),Edit(./\(pattern(for: file)))",
                ]
                break
            }
            let rules = ["Edit", "Write"].flatMap { ["\($0)(./**/*.md)", "\($0)(./**/*.markdown)"] }
            arguments += [
                "--tools", "Read,Grep,Glob,Edit,Write", "--allowedTools",
                (["Read(./**)", "Grep", "Glob"] + rules).joined(separator: ","),
            ]
        }
        if let session = request.sessionID {
            arguments += ["--resume", session]
        } else if request.task == .text, options.contains("--no-session-persistence") {
            arguments.append("--no-session-persistence")
        }
        return arguments
    }

    /// A permission rule for one file name. Characters with a meaning in a rule become `?`, which stands for any one
    /// character. The CLI compares composed characters (ö, not o and ¨).
    static func pattern(for name: String) -> String {
        let plain = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ._-".utf16)
        return String(
            decoding: name.precomposedStringWithCanonicalMapping.utf16.map { plain.contains($0) ? $0 : 0x3F },
            as: UTF16.self)
    }

    static func options(inHelp help: String) -> Set<String> {
        Set(help.matches(of: /--[A-Za-z][A-Za-z-]*/).map { String($0.output) })
    }
}

/// The options of the installed CLI, read once for each version of the file.
private actor OptionCache {
    private struct Known {
        let file: URL
        let date: Date?
        let options: Set<String>
    }
    private var known: Known?

    func value(of claude: URL, runner: any ProcessRunning) async throws -> Set<String> {
        let file = claude.resolvingSymlinksInPath()
        let date = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        if let known, known.file == file, known.date == date { return known.options }
        let help = try await runner.run(claude, arguments: ["--help"], workingDirectory: nil, environment: [:])
        let options = ClaudeCodeProvider.options(inHelp: help.standardOutput)
        known = Known(file: file, date: date, options: options)
        return options
    }
}
