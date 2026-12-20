import Foundation

extension GitRunner {
    /// The name of the default branch: `origin/HEAD`, else `main` or `master`.
    public func defaultBranch(in root: URL) async -> String? {
        if let head = try? await read(["symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"], in: root)
            .trimmingCharacters(in: .whitespacesAndNewlines), head.hasPrefix("origin/")
        {
            return String(head.dropFirst("origin/".count))
        }
        for name in ["main", "master"] {
            for ref in ["refs/heads/" + name, "refs/remotes/origin/" + name]
            where (try? await read(["rev-parse", "--verify", "--quiet", ref], in: root)) != nil {
                return name
            }
        }
        return nil
    }
}
