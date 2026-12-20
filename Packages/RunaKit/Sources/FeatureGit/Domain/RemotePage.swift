import Foundation

/// The web page of a remote.
public enum RemotePage {
    /// `github.com`, or a server of a company such as `github.example.com`.
    public static func isGitHub(_ page: URL) -> Bool {
        let host = page.host()?.lowercased() ?? ""
        return host == "github.com" || host.hasPrefix("github.")
    }

    /// The page that opens a pull request for a branch. Only for GitHub.
    static func pullRequest(on page: URL, from branch: String, to base: String, text: PullRequestText? = nil) -> URL? {
        guard isGitHub(page),
            var parts = URLComponents(url: page, resolvingAgainstBaseURL: false)
        else { return nil }
        parts.path += "/compare/\(base)...\(branch)"
        parts.queryItems = [URLQueryItem(name: "expand", value: "1")]
        if let text {
            // GitHub refuses a very long address.
            parts.queryItems? += [
                URLQueryItem(name: "title", value: text.title),
                URLQueryItem(name: "body", value: String(text.body.prefix(4_000))),
            ]
            // A plus sign would arrive as a space.
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        return parts.url
    }

    /// `git@github.com:a/b.git`, `ssh://git@github.com/a/b` and `https://token@github.com/a/b.git` all lead to
    /// `https://github.com/a/b`. Credentials in the address never get into the page. `nil` for a local path.
    public static func url(for remote: String) -> URL? {
        let remote = remote.trimmingCharacters(in: .whitespacesAndNewlines)
        let host: String
        var path: String
        if let url = URLComponents(string: remote), let scheme = url.scheme?.lowercased(), remote.contains("://") {
            guard ["https", "http", "ssh", "git"].contains(scheme), let name = url.host else { return nil }
            (host, path) = (name, url.path)
        } else if let match = remote.wholeMatch(of: /(?:[^@\/:]+@)?([A-Za-z0-9.-]+):(?!\/\/)(.+)/) {
            (host, path) = (String(match.1), String(match.2))
        } else {
            return nil
        }
        path = path.split(separator: "/").joined(separator: "/")
        if path.hasSuffix(".git") { path.removeLast(4) }
        // One letter is a drive, and a name without a dot is an alias in the user's ssh settings.
        guard host.contains("."), !path.isEmpty else { return nil }
        var page = URLComponents()
        page.scheme = "https"
        page.host = host
        page.path = "/" + path
        return page.url
    }
}
