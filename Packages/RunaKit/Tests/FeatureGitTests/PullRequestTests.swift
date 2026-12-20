import Foundation
import Platform
import Testing

@testable import FeatureGit

/// Never the real GitHub CLI.
private actor FakeGitHub: ProcessRunning {
    let result: ProcessResult
    private(set) var calls: [[String]] = []

    init(_ output: String, error: String = "", exitCode: Int32 = 0) {
        result = ProcessResult(exitCode: exitCode, standardOutput: output, standardError: error)
    }

    func run(
        _ executable: URL, arguments: [String], workingDirectory: URL?, environment: [String: String]
    ) async throws -> ProcessResult {
        calls.append(arguments)
        return result
    }
}

struct PullRequestTests {
    private let git = GitRunner()
    private let root = FileManager.default.temporaryDirectory

    private func service(_ fake: FakeGitHub) -> PullRequestService {
        PullRequestService(processes: fake, executable: { URL(fileURLWithPath: "/fake/gh") })
    }

    @Test func createsWithOneArgumentForEachText() async throws {
        let fake = FakeGitHub("Warning: 1 uncommitted change\nhttps://github.com/a/b/pull/12\n")
        let text = PullRequestText(title: "--web; $(x)", body: "Line\n\n- \"two\"")
        let made = try await service(fake).create(text, from: "runa/x", to: "main", isDraft: true, in: root)
        #expect(made.url.absoluteString == "https://github.com/a/b/pull/12" && made.number == "#12")
        #expect(
            await fake.calls == [
                [
                    "pr", "create", "--title=--web; $(x)", "--body=Line\n\n- \"two\"", "--base=main", "--head=runa/x",
                    "--draft",
                ]
            ])
    }

    @Test func findsAnOpenOneAndShowsErrors() async throws {
        let found = try await service(FakeGitHub("[{\"url\":\"https://github.com/a/b/pull/3\"}]"))
            .existing(for: "x", in: root)
        #expect(found?.number == "#3")
        #expect(try await service(FakeGitHub("[]\n")).existing(for: "x", in: root) == nil)
        let text = PullRequestText(title: "a", body: "")
        await #expect(throws: ProcessFailure(exitCode: 4, message: "To get started, run: gh auth login")) {
            try await service(FakeGitHub("", error: "To get started, run: gh auth login\n", exitCode: 4))
                .create(text, from: "x", to: "main", isDraft: false, in: root)
        }
        await #expect(throws: ProcessFailure.self) {
            try await service(FakeGitHub("done")).create(text, from: "x", to: "main", isDraft: false, in: root)
        }
        #expect(!PullRequestService(executable: { nil }).isInstalled)
    }

    @Test func startsWithTheCommitsOrTheTemplate() async throws {
        let repository = root.appending(path: "runa-pr-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: repository, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: repository) }
        for arguments in [
            ["init", "-q", "-b", "main"], ["config", "user.name", "Test"], ["config", "user.email", "t@example.com"],
            ["config", "commit.gpgsign", "false"], ["config", "core.hooksPath", "/dev/null"],
            ["commit", "-q", "--allow-empty", "-m", "Start"], ["switch", "-q", "-c", "runa/export-spec"],
            ["commit", "-q", "--allow-empty", "-m", "Add the export", "-m", "It was missing."],
        ] { try await git.write(arguments, in: repository) }
        let service = PullRequestService()
        func start() async -> PullRequestText {
            await service.start(for: "runa/export-spec", to: "main", in: repository)
        }
        #expect(await start() == PullRequestText(title: "Add the export", body: "It was missing."))

        try Data("text\n".utf8).write(to: repository.appending(path: "a.md"))
        try await git.write(["add", "."], in: repository)
        try await git.write(["commit", "-q", "-m", "Explain it"], in: repository)
        #expect(await start() == PullRequestText(title: "Export spec", body: "- Add the export\n- Explain it"))
        let material = try await service.material(to: "main", in: repository)
        #expect(material.contains("- Explain it") && material.contains("+text") && !material.contains("Start"))

        let folder = repository.appending(path: ".github", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("## Why\n".utf8).write(to: folder.appending(path: "PULL_REQUEST_TEMPLATE.md"))
        #expect(await start().body == "## Why\n")
        #expect(try await service.material(to: "main", in: repository).contains("<template>\n## Why"))
    }

    @Test func readsTheDraftAndFillsThePage() throws {
        #expect(
            PullRequestText(draft: "# Add it\n\nWhy + how\n") == PullRequestText(title: "Add it", body: "Why + how"))
        #expect(PullRequestText(draft: "Add it") == PullRequestText(title: "Add it", body: ""))
        let page = try #require(URL(string: "https://github.com/a/b"))
        let url = RemotePage.pullRequest(
            on: page, from: "x", to: "main", text: PullRequestText(title: "C++ & more", body: "a\nb"))
        #expect(
            url?.absoluteString
                == "https://github.com/a/b/compare/main...x?expand=1&title=C%2B%2B%20%26%20more&body=a%0Ab")
    }
}
