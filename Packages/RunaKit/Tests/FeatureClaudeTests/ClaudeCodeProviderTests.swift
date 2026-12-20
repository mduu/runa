import Foundation
import Platform
import Testing

@testable import FeatureClaude

struct ClaudeStreamParserTests {
    /// Lines as Claude Code 2.1.353 prints them, shortened.
    @Test(
        arguments: [
            (#"{"type":"system","subtype":"init","session_id":"s1","tools":["Read"]}"#, [.started(sessionID: "s1")]),
            (
                #"{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"text","text":""}}}"#,
                [.textBreak]
            ),
            (
                #"{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use"}}}"#,
                []
            ),
            (
                #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi"}}}"#,
                [.text("Hi")]
            ),
            (#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta"}}}"#, []),
            (
                #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"/r/a.md"}}]}}"#,
                [.activity(AgentActivity(kind: .reading, path: "/r/a.md"))]
            ),
            (
                #"{"type":"user","tool_use_result":{"filePath":"/r/a.md","originalFile":"old\n","structuredPatch":[]}}"#,
                [.wroteFile(path: "/r/a.md", before: "old\n")]
            ),
            (
                #"{"type":"user","tool_use_result":{"type":"create","filePath":"/r/b.md","originalFile":null,"structuredPatch":[]}}"#,
                [.wroteFile(path: "/r/b.md", before: nil)]
            ),
            (#"{"type":"user","tool_use_result":{"type":"text","file":{"filePath":"/r/a.md"}}}"#, []),
            (#"{"type":"user","tool_use_result":"Error: denied"}"#, []),
            (
                #"{"type":"result","subtype":"success","is_error":false,"result":"Done"}"#,
                [.finished(text: "Done", isError: false)]
            ),
            (
                #"{"type":"result","subtype":"error_during_execution","is_error":true,"errors":["No conversation"]}"#,
                [.finished(text: "No conversation", isError: true)]
            ),
            ("not json", []),
        ] as [(String, [AgentEvent])])
    func readsEachMessage(line: String, events: [AgentEvent]) {
        #expect(ClaudeStreamParser.events(in: line) == events)
    }

    @Test func readsTheLimitsAndKeepsAWindowThatAReportDoesNotName() throws {
        let line =
            #"{"type":"rate_limit_event","rate_limit_info":{"unifiedWindows":"#
            + #"{"seven_day":{"utilization":0.72,"resetsAt":4102444800,"status":"allowed"}}}}"#
        guard case .usage(let usage) = try #require(ClaudeStreamParser.events(in: line).first) else {
            Issue.record("No usage")
            return
        }
        #expect(usage.fiveHour == nil)
        #expect(abs((usage.week?.remaining() ?? 0) - 0.28) < 0.001)
        let older = ClaudeUsage(fiveHour: .init(utilization: 0.4, resetsAt: .now.addingTimeInterval(600)))
        #expect(older.merging(usage).fiveHour?.utilization == 0.4)
        let expired = ClaudeUsage(fiveHour: .init(utilization: 0.4, resetsAt: .now.addingTimeInterval(-600)))
        #expect(expired.merging(usage).fiveHour == nil)
    }
}

struct ClaudeCodeProviderTests {
    private func request(_ task: AgentTask, session: String? = nil) -> AgentRequest {
        AgentRequest(
            task: task, prompt: "p", systemPrompt: "s", directory: FileManager.default.temporaryDirectory,
            model: "haiku", sessionID: session)
    }

    private func value(_ option: String, in arguments: [String]) -> String? {
        arguments.firstIndex(of: option).map { arguments[$0 + 1] }
    }

    @Test func eachTaskHasItsOwnTools() {
        for task in [AgentTask.text, .question, .order] {
            let arguments = ClaudeCodeProvider.arguments(for: request(task), options: [])
            #expect(arguments.contains("--restricted") && arguments.contains("--strict-mcp-config"))
            #expect(value("--permission-mode", in: arguments) == "dontAsk")
            #expect(!arguments.joined(separator: " ").contains("Bash"))
        }
        let text = ClaudeCodeProvider.arguments(for: request(.text), options: [])
        #expect(value("--tools", in: text)?.isEmpty == true)
        let question = ClaudeCodeProvider.arguments(for: request(.question), options: [])
        #expect(value("--tools", in: question) == "Read,Grep,Glob" && !question.contains("--allowedTools"))
        let order = ClaudeCodeProvider.arguments(for: request(.order, session: "s1"), options: [])
        let rules = value("--allowedTools", in: order)?.split(separator: ",") ?? []
        #expect(
            rules.filter { $0.hasPrefix("Edit") || $0.hasPrefix("Write") }.allSatisfy {
                $0.hasSuffix("(./**/*.md)") || $0.hasSuffix("(./**/*.markdown)")
            })
        #expect(value("--resume", in: order) == "s1")
    }

    /// The names were tried with Claude Code 2.1.353: it changed the file and refused its neighbour.
    @Test(arguments: [
        ("todo.md", "todo.md"), ("Notes (1), [x].md", "Notes ?1?? ?x?.md"), ("Gr\u{F6}sse.md", "Gr?sse.md"),
        ("Gro\u{308}sse \u{1F680}.md", "Gr?sse ??.md"), ("*.md", "?.md"),
    ])
    func anOrderForOneFileCanChangeOnlyThisFile(name: String, pattern: String) {
        var order = request(.order)
        order.onlyFile = name
        let arguments = ClaudeCodeProvider.arguments(for: order, options: [])
        #expect(value("--tools", in: arguments) == "Read,Edit,Write")
        #expect(value("--allowedTools", in: arguments) == "Read(./**),Edit(./\(pattern))")
        var question = request(.question)
        question.onlyFile = name
        #expect(value("--tools", in: ClaudeCodeProvider.arguments(for: question, options: [])) == "Read")
    }

    /// A shell script in place of the CLI.
    private func fake(_ script: String, options: [String] = ClaudeCodeProvider.requiredOptions) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "runa-claude-\(UUID()).sh")
        let text = "#!/bin/sh\nif [ \"$1\" = \"--help\" ]; then echo '\(options.joined(separator: " "))'; exit 0; fi\n"
        try Data((text + script).utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private func events(of claude: URL) async throws -> [AgentEvent] {
        var result: [AgentEvent] = []
        for try await event in ClaudeCodeProvider(executable: { claude }).run(request(.text)) { result.append(event) }
        return result
    }

    @Test func passesThePromptOnStandardInputAndReadsTheAnswer() async throws {
        let claude = try fake(#"read p; printf '{"type":"result","is_error":false,"result":"%s"}' "$p""#)
        defer { try? FileManager.default.removeItem(at: claude) }
        #expect(try await events(of: claude) == [.finished(text: "p", isError: false)])
    }

    @Test func refusesACLIWithoutTheLimitsAndReportsItsErrors() async throws {
        let old = try fake("exit 0", options: ["--tools"])
        let broken = try fake("echo broken >&2; exit 3")
        let silent = try fake("exit 0")
        defer { for url in [old, broken, silent] { try? FileManager.default.removeItem(at: url) } }
        await #expect(throws: AgentError.self) { try await events(of: old) }
        await #expect(throws: AgentError.failed("broken")) { try await events(of: broken) }
        await #expect(throws: AgentError.self) { try await events(of: silent) }
        await #expect(throws: AgentError.notInstalled) {
            for try await _ in ClaudeCodeProvider(executable: { nil }).run(request(.text)) {}
        }
    }

    @Test func stoppingEndsTheProcess() async throws {
        let marker = FileManager.default.temporaryDirectory.appending(path: "runa-pid-\(UUID())")
        let claude = try fake(
            "echo $$ > '\(marker.path)'\necho '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"s\"}'\nexec sleep 60"
        )
        defer { for url in [claude, marker] { try? FileManager.default.removeItem(at: url) } }
        for try await _ in ClaudeCodeProvider(executable: { claude }).run(request(.text)) { break }
        let pid = try #require(
            Int32(try String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        for _ in 0..<100 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(kill(pid, 0) != 0)
    }
}
