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

    /// The text of a file in a commit, with LF. Empty if the file or the commit does not exist.
    /// - Parameter path: from the top of the repository, or from `root` with `./` in front.
    func text(of path: String, at revision: String, in root: URL) async -> String {
        let text = (try? await git.read(["show", revision + ":" + path], in: root)) ?? ""
        let plain = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        return plain.replacingOccurrences(of: "\r\n", with: "\n")
    }
}
