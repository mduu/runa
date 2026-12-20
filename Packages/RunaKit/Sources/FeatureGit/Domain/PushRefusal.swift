import Foundation

/// Reads why a server refused a push.
enum PushRefusal {
    /// The branch takes no direct push. Servers say it in their own words, also to a git in a different language.
    static func isProtectedBranch(_ message: String) -> Bool {
        let text = message.lowercased()
        // Also a rule of GitHub's, but a different branch does not help.
        guard !text.contains("push cannot contain secrets") else { return false }
        return [
            // GitHub: branch protection and rules.
            "gh006", "gh013", "protected branch", "changes must be made through a pull request",
            // Azure DevOps, GitLab, Bitbucket.
            "tf402455", "you must use a pull request", "not allowed to push code to protected",
            "only be modified through pull requests",
        ].contains { text.contains($0) }
    }
}
