import Foundation

extension GitService {
    /// The page of `origin`, or of the only remote.
    func webPage(of root: URL) async -> URL? {
        let names = ((try? await git.read(["remote"], in: root)) ?? "").split(separator: "\n").map(String.init)
        guard let name = names.contains("origin") ? "origin" : names.first else { return nil }
        return (try? await git.read(["remote", "get-url", "--", name], in: root)).flatMap(RemotePage.url)
    }
}

/// The history of one file. Runa only reads it.
extension GitService {
    /// The newest commits first, also from before a rename.
    func history(of path: String, in root: URL, limit: Int = 300) async throws -> [FileCommit] {
        let output = try await git.read(
            [
                "--literal-pathspecs", "log", "--follow", "-z", "--numstat", "--format=" + FileHistoryParser.format,
                "-n", String(limit), "--", path,
            ], in: root)
        return FileHistoryParser.parse(output)
    }

    /// Where the server and the default branch stand in `commits`, as of the last fetch or push.
    func marks(of commits: [FileCommit], path: String, in root: URL) async -> HistoryMarks {
        var marks = HistoryMarks()
        if let remotes = try? await git.read(["remote"], in: root), !remotes.isEmpty {
            marks.unpushed = await self.commits(without: "--remotes", in: root)
        }
        guard let name = await git.defaultBranch(in: root) else { return marks }
        let (mac, server) = ("refs/heads/" + name, "refs/remotes/origin/" + name)
        let notInServer = await self.commits(without: server, in: root)
        marks.mainName = name
        marks.main = HistoryMarks.main(
            name, in: commits, mac: await self.commits(without: mac, in: root), server: notInServer)
        let newest = notInServer == nil ? mac : server
        let count = try? await git.read(
            ["--literal-pathspecs", "rev-list", "--count", "HEAD.." + newest, "--", path], in: root)
        marks.newerInMain = count.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
        return marks
    }

    /// The commits of the open branch that a reference does not have. `nil` if the reference does not exist.
    private func commits(without reference: String, in root: URL) async -> Set<String>? {
        (try? await git.read(["rev-list", "HEAD", "--not", reference, "--"], in: root))
            .map { Set($0.split(separator: "\n").map(String.init)) }
    }

    /// The text of a file in a commit, with LF. Empty if the file or the commit does not exist.
    /// - Parameter path: from the top of the repository, or from `root` with `./` in front.
    func text(of path: String, at revision: String, in root: URL) async -> String {
        let text = (try? await git.read(["show", revision + ":" + path], in: root)) ?? ""
        let plain = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        return plain.replacingOccurrences(of: "\r\n", with: "\n")
    }
}
