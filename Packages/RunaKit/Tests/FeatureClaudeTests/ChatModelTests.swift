import Foundation
import Platform
import Synchronization
import Testing

@testable import FeatureClaude

/// Plays back events and writes files like an agent.
private final class FakeAgent: AgentProvider {
    enum Step: Sendable {
        case event(AgentEvent)
        case write(String, Data)
        case hang
    }

    let steps: [Step]
    let requests = Mutex<[AgentRequest]>([])
    var isInstalled: Bool { true }

    init(_ steps: [Step]) { self.steps = steps }

    func run(_ request: AgentRequest) -> AsyncThrowingStream<AgentEvent, any Error> {
        requests.withLock { $0.append(request) }
        return AsyncThrowingStream { continuation in
            let task = Task {
                for step in steps {
                    switch step {
                    case .event(let event): continuation.yield(event)
                    case .write(let path, let data):
                        let url = request.directory.appending(path: path)
                        let before = try? Data(contentsOf: url)
                        try data.write(to: url)
                        // The CLI reports LF only.
                        let text = before.map {
                            String(decoding: $0, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
                        }
                        continuation.yield(.wroteFile(path: url.path, before: text))
                    case .hang: try await Task.sleep(for: .seconds(60))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

@MainActor
struct ChatModelTests {
    private struct Place {
        let root: URL
        let support: URL

        init() throws {
            let base = FileManager.default.temporaryDirectory.appending(path: "runa-chat-\(UUID())")
            root = base.appending(path: "repo", directoryHint: .isDirectory)
            support = base.appending(path: "support", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }

        func data(_ path: String) -> Data? { try? Data(contentsOf: root.appending(path: path)) }
        func write(_ text: String, _ path: String) throws {
            try Data(text.utf8).write(to: root.appending(path: path))
        }
        func remove() { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }

        @MainActor func model(_ agent: FakeAgent) -> ChatModel {
            ChatModel(
                provider: agent,
                archive: OrderArchive(directory: support.appending(path: "orders", directoryHint: .isDirectory)),
                directory: support)
        }

        func request(_ text: String, _ task: AgentTask, paths: [String] = []) -> ChatModel.Request {
            ChatModel.Request(
                text: text, task: task, repository: root, root: root, paths: paths,
                context: ChatContext(documentPath: "a.md"), model: "haiku", language: "")
        }
    }

    @Test func anOrderIsMarkedAndItsUndoBringsTheSameBytesBack() async throws {
        let place = try Place()
        defer { place.remove() }
        let original = "\u{FEFF}# A\r\n\r\nOne  \r\n"
        try place.write(original, "a.md")
        try place.write("untouched", "b.md")
        let model = place.model(
            FakeAgent([
                .event(.started(sessionID: "s")), .write("a.md", Data("# A\r\n1".utf8)),
                .write("new.md", Data("# New".utf8)), .write("a.md", Data("# A\r\n2".utf8)),
                .event(.text("Done")), .event(.finished(text: "Done", isError: false)),
            ]))
        model.send(place.request("Change it", .order, paths: ["a.md", "b.md"]))
        await model.wait()
        let order = try #require(model.messages(of: place.root).last)
        #expect(order.text == "Done" && order.problem == nil)
        #expect(order.changes.map(\.path) == ["a.md", "new.md"] && order.changes.map(\.isNew) == [false, true])
        #expect(model.marked[place.root.path] == ["a.md", "new.md"])

        // The chat and the undo survive a restart.
        let restored = place.model(FakeAgent([]))
        await restored.undo(order.id, repository: place.root)
        #expect(place.data("a.md") == Data(original.utf8))
        #expect(place.data("new.md") == nil && place.data("b.md") == Data("untouched".utf8))
        #expect(restored.marked.isEmpty && restored.messages(of: place.root).last?.isUndone == true)
    }

    /// Tidying up old copies runs at the start and after *New Chat*. It must not take the copies of a new order.
    @Test func aNewOrderKeepsItsCopiesWhileOldOnesGo() async throws {
        let place = try Place()
        defer { place.remove() }
        for _ in 0..<20 {
            try place.write("one", "a.md")
            let model = place.model(FakeAgent([.write("a.md", Data("two".utf8))]))
            model.clear(place.root)
            model.send(place.request("Change it", .order, paths: ["a.md"]))
            await model.wait()
            let id = try #require(model.messages(of: place.root).last?.id)
            await model.undo(id, repository: place.root)
            #expect(place.data("a.md") == Data("one".utf8))
        }
    }

    @Test func undoNeverTouchesAFileThatChangedAfterTheOrder() async throws {
        let place = try Place()
        defer { place.remove() }
        try place.write("one", "a.md")
        let model = place.model(FakeAgent([.write("a.md", Data("two".utf8)), .write("n.md", Data("n".utf8))]))
        model.send(place.request("Change it", .order, paths: ["a.md"]))
        await model.wait()
        try place.write("two and mine", "a.md")
        try place.write("n and mine", "n.md")
        let id = try #require(model.messages(of: place.root).last?.id)
        await model.undo(id, repository: place.root)
        #expect(place.data("a.md") == Data("two and mine".utf8) && place.data("n.md") == Data("n and mine".utf8))
        #expect(model.messages(of: place.root).last?.keptPaths == ["a.md", "n.md"])
        #expect(model.marked[place.root.path] == ["a.md", "n.md"])
    }

    @Test func undoKeepsWhatTheUserTypedWhileTheOrderRan() async throws {
        let place = try Place()
        defer { place.remove() }
        try place.write("one\r\n", "a.md")
        let archive = OrderArchive(directory: place.support)
        let order = UUID()
        try await archive.begin(order, root: place.root, paths: ["a.md"])
        // The user saved, then Claude wrote.
        try place.write("claude\r\n", "a.md")
        let changes = await archive.record(
            place.root.appending(path: "a.md").path, before: "one typed\n", in: [], order: order, root: place.root)
        #expect(await archive.undo(changes, order: order, root: place.root).isEmpty)
        #expect(place.data("a.md") == Data("one typed\r\n".utf8))
    }

    @Test func theMarkGoesAlongToADifferentWorkingCopy() async throws {
        let place = try Place()
        defer { place.remove() }
        try place.write("old", "a.md")
        let model = place.model(
            FakeAgent([.write("a.md", Data("new".utf8)), .event(.finished(text: "", isError: false))]))
        model.send(place.request("Change it", .order, paths: ["a.md"]))
        await model.wait()
        let other = URL(fileURLWithPath: "/main")
        model.copyMarks(of: ["a.md", "b.md"], from: place.root, to: other)
        #expect(model.isMarked("a.md", in: other) && !model.isMarked("b.md", in: other))
    }

    @Test func aChatAboutOneFileLimitsEachRunToTheFile() async throws {
        let place = try Place()
        defer { place.remove() }
        let agent = FakeAgent([.event(.finished(text: "Done", isError: false))])
        let model = place.model(agent)
        var request = place.request("Change it", .order, paths: ["a.md"])
        request.repository = place.root.appending(path: "a.md")
        request.onlyFile = "a.md"
        model.send(request)
        await model.wait()
        let sent = try #require(agent.requests.withLock { $0.first })
        #expect(sent.onlyFile == "a.md" && sent.systemPrompt == Prompts.singleFile)
        #expect(sent.prompt.contains("edit the file `a.md`, and nothing else"))
        #expect(model.messages(of: request.repository).count == 2 && model.messages(of: place.root).isEmpty)
    }

    @Test func stoppingKeepsWhatWasWrittenAndMarksIt() async throws {
        let place = try Place()
        defer { place.remove() }
        let model = place.model(FakeAgent([.write("a.md", Data("new".utf8)), .hang]))
        model.send(place.request("Write", .order))
        for _ in 0..<200 where model.marked.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        model.stop()
        await model.wait()
        #expect(model.running == nil && model.messages(of: place.root).last?.problem == "Stopped")
        #expect(model.isMarked("a.md", in: place.root) && place.data("a.md") == Data("new".utf8))
        model.keepMarks(changed: [], in: place.root)
        #expect(model.marked.isEmpty)
    }

    @Test func aFollowUpResumesAndANewFolderGetsTheConversation() async throws {
        let place = try Place()
        defer { place.remove() }
        let agent = FakeAgent([
            .event(.started(sessionID: "s1")), .event(.text("Blue")), .event(.finished(text: "Blue", isError: false)),
        ])
        let model = place.model(agent)
        model.send(place.request("Which colour?", .question))
        await model.wait()
        model.send(place.request("Why?", .question))
        await model.wait()
        var elsewhere = place.request("Write it down", .order)
        elsewhere.root = place.support
        model.send(elsewhere)
        await model.wait()
        let requests = agent.requests.withLock { $0 }
        #expect(requests.map(\.sessionID) == [nil, "s1", nil])
        #expect(!requests[1].prompt.contains("Which colour?"))
        #expect(requests[2].prompt.contains("User: Which colour?") && requests[2].prompt.contains("You: Blue"))
        #expect(requests[0].prompt.contains("`a.md`"))
        // The CLI keeps the first system prompt, so the kind of a message must stand in the message.
        #expect(Set(requests.map(\.systemPrompt)).count == 1)
        #expect(requests[0].prompt.contains("is a question") && requests[2].prompt.contains("is an order"))
    }
}

@MainActor
struct ProposalModelTests {
    private let source = ProposalSource(
        document: URL(fileURLWithPath: "/r/a.md"), range: NSRange(location: 2, length: 9), text: "  old text\n\n")

    @Test func aProposalKeepsTheSpaceAroundTheText() async {
        let agent = FakeAgent([.event(.text("new")), .event(.finished(text: "\nnew text\n", isError: false))])
        let model = ProposalModel(provider: agent)
        model.present(source)
        #expect(model.accept() == nil)
        model.start(.shorter, model: "haiku")
        await model.wait()
        #expect(model.phase == .ready && model.text == "  new text\n\n")
        model.refine("Use simple words.")
        await model.wait()
        #expect(agent.requests.withLock { $0.last?.prompt.contains("Also: Use simple words.") } == true)
        let result = model.accept()
        #expect(result?.text == "  new text\n\n" && result?.source == source)
        #expect(model.source == nil)
    }

    @Test func anErrorIsNeverOfferedAsText() async {
        let model = ProposalModel(
            provider: FakeAgent([.event(.text("half")), .event(.finished(text: "Not logged in", isError: true))]))
        model.present(source)
        model.start(.clearer, model: "haiku")
        await model.wait()
        #expect(model.phase == .failed("Not logged in") && model.accept() == nil)
    }
}
