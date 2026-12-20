import Foundation
import Platform

/// A pull request on GitHub.
public struct PullRequest: Codable, Equatable, Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    /// `#12`, from the address.
    public var number: String { "#" + url.lastPathComponent }
}

/// What a new pull request starts with.
public struct PullRequestText: Equatable, Sendable {
    public var title: String
    public var body: String
}

/// Creates pull requests with the user's GitHub CLI and its own login. Runa has no credentials (specs/architecture.md
/// §9.2).
public struct PullRequestService: Sendable {
    private let git: GitRunner
    private let processes: any ProcessRunning
    private let executable: @Sendable () -> URL?

    public init(
        git: GitRunner = GitRunner(), processes: any ProcessRunning = SystemProcessRunner(),
        executable: @escaping @Sendable () -> URL? = { ExecutableLocator.locate("gh") }
    ) {
        self.git = git
        self.processes = processes
        self.executable = executable
    }

    public var isInstalled: Bool { executable() != nil }

    /// The open pull request of a branch.
    public func existing(for branch: String, in root: URL) async throws -> PullRequest? {
        struct Entry: Decodable { let url: URL }
        let output = try await run(
            ["pr", "list", "--head=" + branch, "--state=open", "--limit=1", "--json=url"], in: root)
        return try JSONDecoder().decode([Entry].self, from: Data(output.utf8)).first.map { PullRequest(url: $0.url) }
    }

    public func create(
        _ text: PullRequestText, from branch: String, to base: String, isDraft: Bool, in root: URL
    ) async throws -> PullRequest {
        // One argument each, so that a title with a dash in front is no flag.
        let output = try await run(
            ["pr", "create", "--title=" + text.title, "--body=" + text.body, "--base=" + base, "--head=" + branch]
                + (isDraft ? ["--draft"] : []), in: root)
        guard
            let line = output.split(whereSeparator: \.isWhitespace).last(where: { $0.hasPrefix("https://") }),
            let url = URL(string: String(line))
        else { throw ProcessFailure(exitCode: 0, message: String(localized: "GitHub gave no link back.")) }
        return PullRequest(url: url)
    }

    private func run(_ arguments: [String], in root: URL) async throws -> String {
        guard let gh = executable() else { throw ProcessFailure(exitCode: 127, message: "gh") }
        let result = try await processes.run(
            gh, arguments: arguments, workingDirectory: root,
            environment: ["GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1", "NO_COLOR": "1"])
        guard result.exitCode == 0 else {
            throw ProcessFailure(
                exitCode: result.exitCode,
                message: result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result.standardOutput
    }

    // MARK: Text

    /// From the commits of the branch, or from the template of the repository.
    func start(for branch: String, to base: String, in root: URL) async -> PullRequestText {
        let range = await range(to: base, in: root)
        let log = (try? await git.read(["log", "--reverse", "--format=%s%x00%b%x01", range, "--"], in: root)) ?? ""
        let commits = log.split(separator: "\u{1}").map { entry in
            entry.split(separator: "\0", maxSplits: 1, omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }.filter { $0.first?.isEmpty == false }
        let template = await Task.detached { Self.template(in: root) }.value
        if commits.count == 1, let commit = commits.first {
            return PullRequestText(title: commit[0], body: template ?? (commit.count > 1 ? commit[1] : ""))
        }
        return PullRequestText(
            title: Self.title(of: branch), body: template ?? commits.map { "- " + $0[0] }.joined(separator: "\n"))
    }

    /// The commits, the template and the diff, for the draft by Claude.
    func material(to base: String, in root: URL) async throws -> String {
        let range = await range(to: base, in: root)
        let log = try await git.read(["log", "--reverse", "--format=- %s%n%b", range, "--"], in: root)
        let diff = try await git.read(
            ["diff", "--no-ext-diff", range.replacingOccurrences(of: "..", with: "..."), "--"], in: root)
        let template = await Task.detached { Self.template(in: root) }.value
        return "<commits>\n\(log)\n</commits>\n" + (template.map { "<template>\n\($0)\n</template>\n" } ?? "")
            + "<diff>\n\(diff)\n</diff>"
    }

    /// The server's state counts: the local branch can be old.
    private func range(to base: String, in root: URL) async -> String {
        let remote = "refs/remotes/origin/" + base
        let exists = (try? await git.read(["rev-parse", "--verify", "--quiet", remote], in: root)) != nil
        return (exists ? remote : "refs/heads/" + base) + "..HEAD"
    }

    /// `runa/export-spec` → `Export spec`
    static func title(of branch: String) -> String {
        let name = branch.split(separator: "/").last.map(String.init) ?? branch
        let words = name.split { "-_".contains($0) }.joined(separator: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// The places that GitHub knows for one template.
    private static func template(in root: URL) -> String? {
        for folder in [".github", "", "docs"] {
            let directory = folder.isEmpty ? root : root.appending(path: folder, directoryHint: .isDirectory)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            if let name = names.first(where: { $0.lowercased() == "pull_request_template.md" }),
                let text = try? String(contentsOf: directory.appending(path: name), encoding: .utf8)
            {
                return text
            }
        }
        return nil
    }
}
