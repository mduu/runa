import Foundation
import Observation

/// The text that a writing tool works on.
public struct ProposalSource: Equatable, Sendable {
    /// Names the document, so that a proposal never goes into a different one.
    public let document: URL
    /// The range in the document in UTF-16 units.
    public let range: NSRange
    public let text: String

    public init(document: URL, range: NSRange, text: String) {
        self.document = document
        self.range = range
        self.text = text
    }
}

/// A writing tool's result. Nothing is in the document until the user accepts it (specs/architecture.md §11.3).
@MainActor
@Observable
public final class ProposalModel {
    public enum Phase: Equatable, Sendable {
        /// The user picks a tool.
        case choosing
        case writing, ready
        case failed(String)
    }

    public private(set) var source: ProposalSource?
    public private(set) var phase = Phase.choosing
    public private(set) var tool: WritingTool?
    /// The new text while it streams.
    public private(set) var text = ""

    @ObservationIgnored public var onUsage: (ClaudeUsage) -> Void = { _ in }
    @ObservationIgnored private let provider: any AgentProvider
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var refinement: String?
    @ObservationIgnored private var model = ""

    public init(provider: any AgentProvider = ClaudeCodeProvider()) { self.provider = provider }

    public func present(_ source: ProposalSource) {
        dismiss()
        self.source = source
    }

    public func start(_ tool: WritingTool, refinement: String? = nil, model: String) {
        guard let source else { return }
        task?.cancel()
        self.tool = tool
        self.refinement = refinement
        self.model = model
        text = ""
        phase = .writing
        let request = AgentRequest(
            task: .text, prompt: Prompts.tool(tool, text: source.text, refinement: refinement),
            systemPrompt: Prompts.writingTool, directory: FileManager.default.temporaryDirectory, model: model)
        task = Task { await run(request) }
    }

    public func tryAgain() {
        if let tool { start(tool, refinement: refinement, model: model) }
    }

    public func refine(_ wish: String) {
        guard let tool else { return }
        start(tool, refinement: [refinement, wish].compactMap(\.self).joined(separator: " "), model: model)
    }

    private func run(_ request: AgentRequest) async {
        do {
            var answer = ""
            for try await event in provider.run(request) {
                guard !Task.isCancelled else { return }
                switch event {
                case .text(let delta):
                    answer += delta
                    text = answer
                case .usage(let usage): onUsage(usage)
                case .finished(let result, let isError):
                    if isError { throw AgentError.failed(result) }
                    answer = result
                default: break
                }
            }
            guard !Task.isCancelled, let source else { return }
            text = Self.fitted(answer, to: source.text)
            phase = text.isEmpty ? .failed(String(localized: "The answer is empty.")) : .ready
        } catch {
            if !Task.isCancelled { phase = .failed(error.localizedDescription) }
        }
    }

    /// The result, if it is complete. Ends the proposal.
    public func accept() -> (source: ProposalSource, text: String)? {
        guard phase == .ready, let source else { return nil }
        let text = text
        dismiss()
        return (source, text)
    }

    public func dismiss() {
        task?.cancel()
        task = nil
        source = nil
        tool = nil
        refinement = nil
        text = ""
        phase = .choosing
    }

    func wait() async { await task?.value }

    /// Models drop or add blank space around a text. The document keeps what it had there.
    static func fitted(_ answer: String, to original: String) -> String {
        let core = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !core.isEmpty else { return "" }
        let isSpace: (Character) -> Bool = { $0.isWhitespace }
        let start = original.prefix(while: isSpace)
        guard start.count < original.count else { return core }
        let end = String(original.reversed().prefix(while: isSpace).reversed())
        return start + core + end
    }
}

/// A commit message from a diff. No tools.
public struct CommitMessageWriter: Sendable {
    private let provider: any AgentProvider

    public init(provider: any AgentProvider = ClaudeCodeProvider()) { self.provider = provider }

    public func message(for diff: String, model: String) async throws -> String {
        try await provider.answer(
            to: "<diff>\n\(diff.prefix(AgentRequest.materialLimit))\n</diff>", with: Prompts.commitMessage, model: model
        )
    }
}

/// The title and the description of a pull request, from its commits and its diff. No tools.
public struct PullRequestWriter: Sendable {
    private let provider: any AgentProvider

    public init(provider: any AgentProvider = ClaudeCodeProvider()) { self.provider = provider }

    /// The first line is the title.
    public func text(for material: String, model: String) async throws -> String {
        try await provider.answer(
            to: String(material.prefix(AgentRequest.materialLimit)), with: Prompts.pullRequest, model: model)
    }
}

extension AgentRequest {
    /// A longer diff does not make the text better.
    static let materialLimit = 60_000
}

extension AgentProvider {
    /// One answer to one text.
    fileprivate func answer(to prompt: String, with systemPrompt: String, model: String) async throws -> String {
        let request = AgentRequest(
            task: .text, prompt: prompt, systemPrompt: systemPrompt,
            directory: FileManager.default.temporaryDirectory, model: model)
        for try await event in run(request) {
            if case .finished(let text, let isError) = event {
                if isError { throw AgentError.failed(text) }
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        throw CancellationError()
    }
}
