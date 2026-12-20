import DesignSystem
import FeatureClaude
import FeatureGit
import Foundation
import RunaCore
import SwiftUI

/// Pull requests: asked for after a push if the default branch takes no direct changes, else on a click
/// (specs/architecture.md §9.2).
extension AppModel {
    /// A branch that can have a pull request: not the default one, and the repository is on GitHub.
    private func pullRequest(for root: URL) async -> PullRequestSheet.Request? {
        guard let place = library.location(of: root), let branch = place.worktree?.branch else { return nil }
        await loadBranchFacts(of: place.folder)
        let base = defaultBranch(of: place.folder)
        guard branch != base, let page = await git.webPage(of: root), RemotePage.isGitHub(page) else { return nil }
        return .init(root: root, branch: branch, base: base, page: page)
    }

    /// For the menus: without a look at the remote.
    func canHavePullRequest(_ root: URL) -> Bool {
        guard let place = library.location(of: root), let branch = place.worktree?.branch else { return false }
        return branch != defaultBranch(of: place.folder) && knownPullRequest(for: root) == nil
    }

    func knownPullRequest(for root: URL) -> PullRequest? {
        pullRequestKey(root).flatMap { pullRequests[$0] }.map(PullRequest.init(url:))
    }

    private func pullRequestKey(_ root: URL) -> String? {
        guard let place = library.location(of: root), let branch = place.worktree?.branch else { return nil }
        return place.folder.url.path + "\n" + branch
    }

    func remember(_ pullRequest: PullRequest, for root: URL) {
        guard let key = pullRequestKey(root) else { return }
        pullRequests[key] = pullRequest.url
        defaults.set(pullRequests.mapValues(\.absoluteString), forKey: AppSettings.pullRequests)
    }

    static func loadPullRequests(_ defaults: UserDefaults) -> [String: URL] {
        (defaults.dictionary(forKey: AppSettings.pullRequests) as? [String: String] ?? [:])
            .compactMapValues(URL.init(string:))
    }

    /// On a click. Pushes first if the server does not have all commits: the button says so.
    func requestPullRequest(_ root: URL) {
        Task {
            guard let status = library.roots[root.path]?.status else { return }
            if status.upstream == nil || status.ahead > 0 {
                wantsPullRequest = root
                await git.push(root)
            } else {
                await presentPullRequest(root, isRequested: true)
            }
        }
    }

    /// After each push that worked.
    func pushEnded(_ root: URL) async {
        let isRequested = wantsPullRequest == root
        wantsPullRequest = nil
        guard let place = library.location(of: root) else { return }
        await loadBranchFacts(of: place.folder)
        if isRequested || isProtected(place.folder) { await presentPullRequest(root, isRequested: isRequested) }
    }

    /// For screenshots: without a look at GitHub.
    func showPullRequestSheet(_ root: URL) {
        Task { pullRequestRequest = await pullRequest(for: root) }
    }

    private func presentPullRequest(_ root: URL, isRequested: Bool) async {
        guard knownPullRequest(for: root) == nil, let request = await pullRequest(for: root) else {
            if isRequested, knownPullRequest(for: root) == nil {
                errorMessage = String(localized: "Runa can create pull requests only for branches on GitHub.")
            }
            return
        }
        guard isRequested || !declinedPullRequests.contains(request.id) else { return }
        // Somebody can have made one already. Without an answer, the sheet comes and shows the error when it matters.
        if pullRequestService.isInstalled,
            let existing = try? await pullRequestService.existing(for: request.branch, in: root)
        {
            remember(existing, for: root)
            return
        }
        declinedPullRequests.insert(request.id)
        pullRequestRequest = request
    }

    func pullRequestDraft(for material: String) async throws -> String {
        try await PullRequestWriter().text(for: material, model: writingModel)
    }
}

struct PullRequestSheets: ViewModifier {
    @Bindable var model: AppModel

    func body(content: Content) -> some View {
        content.sheet(item: $model.pullRequestRequest) { request in
            PullRequestSheet(
                request: request, service: model.pullRequestService,
                draft: model.chat.isInstalled ? { try await model.pullRequestDraft(for: $0) } : nil,
                found: { model.remember($0, for: request.root) }
            )
            .presentationBackground(RunaColor.surfacePrimary)
        }
    }
}

/// The link of the pull request with a copy button, or the button to create one.
struct PullRequestButtons: View {
    let model: AppModel
    let root: URL
    var willOpen: () -> Void = {}
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let known = model.knownPullRequest(for: root) {
            Button("Pull Request \(known.number)", systemImage: "arrow.up.right") { openURL(known.url) }
                .help(Text(verbatim: known.url.absoluteString))
            CopyButton(text: known.url.absoluteString, title: "Copy the link of the pull request")
        } else if model.canHavePullRequest(root), let status = model.library.roots[root.path]?.status {
            Button(
                status.upstream == nil || status.ahead > 0
                    ? "Push and Create Pull Request…" : "Create Pull Request…"
            ) {
                willOpen()
                model.requestPullRequest(root)
            }
            .disabled(model.git.running != nil || status.operation != nil)
        }
    }
}
