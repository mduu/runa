import Foundation
import Synchronization
import Testing

@testable import FeatureClaude

private final class UsageAgent: AgentProvider {
    let isInstalled: Bool
    let events: [AgentEvent]
    let requests = Mutex<[AgentRequest]>([])

    init(_ events: [AgentEvent], isInstalled: Bool = true) {
        self.events = events
        self.isInstalled = isInstalled
    }

    func run(_ request: AgentRequest) -> AsyncThrowingStream<AgentEvent, any Error> {
        requests.withLock { $0.append(request) }
        return AsyncThrowingStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }
    }

    var count: Int { requests.withLock { $0.count } }
}

@MainActor
struct ClaudeUsageModelTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "runa-usage-\(UUID())")
    private let usage = ClaudeUsage(week: .init(utilization: 0.4, resetsAt: .now.addingTimeInterval(9_000)))

    @Test func asksOnceAndRemembersTheAnswerForTheNextLaunch() async {
        defer { try? FileManager.default.removeItem(at: directory) }
        let agent = UsageAgent([.usage(usage), .finished(text: "ok", isError: false)])
        let model = ClaudeUsageModel(provider: agent, directory: directory)
        #expect(model.usage == nil)
        await model.refreshIfOlder(than: 300)
        await model.refreshIfOlder(than: 300)
        #expect(agent.count == 1 && model.usage == usage && model.failure == nil)
        let request = agent.requests.withLock { $0[0] }
        #expect(request.task == .text && request.model == "haiku" && request.prompt == "Reply with: ok")

        let next = ClaudeUsageModel(provider: agent, directory: directory)
        await next.refreshIfOlder(than: 300)
        #expect(agent.count == 1 && next.usage?.week?.utilization == 0.4)
    }

    @Test func aFailureIsShownAndNotRepeatedAtOnce() async {
        defer { try? FileManager.default.removeItem(at: directory) }
        let agent = UsageAgent([.finished(text: "Log in", isError: true)])
        let model = ClaudeUsageModel(provider: agent, directory: directory)
        await model.refreshIfOlder(than: 300)
        await model.refreshIfOlder(than: 300)
        #expect(agent.count == 1 && model.failure == "Log in" && !model.isRefreshing)
        model.report(usage)
        #expect(model.failure == nil)
    }

    @Test func asksNothingWithoutClaudeCode() async {
        let agent = UsageAgent([], isInstalled: false)
        await ClaudeUsageModel(provider: agent, directory: directory).refreshIfOlder(than: 0)
        #expect(agent.requests.withLock { $0.isEmpty })
    }

    @Test func fableHasAWindowOfItsOwnAndLevels() throws {
        let line =
            #"{"type":"rate_limit_event","rate_limit_info":{"unifiedWindows":"#
            + #"{"seven_day_overage_included":{"utilization":0.95,"resetsAt":4102444800,"status":"allowed"}}}}"#
        guard case .usage(let usage) = try #require(ClaudeStreamParser.events(in: line).first) else {
            Issue.record("No usage")
            return
        }
        #expect(usage.fable?.utilization == 0.95)
        #expect(usage.merging(self.usage).fable == usage.fable)
        #expect([0.21, 0.2, 0.09].map(ClaudeUsage.Level.init(remaining:)) == [.plenty, .low, .critical])
    }
}
