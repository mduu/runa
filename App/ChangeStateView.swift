import DesignSystem
import FeatureGit
import RunaCore
import SwiftUI

/// Always in view: how far the changes have come. A click explains each step and offers the next one.
struct ChangeStateButton: View {
    let model: AppModel
    @State private var isPresented = false

    var body: some View {
        if let status = model.currentStatus {
            let state = ChangeState(status)
            Button {
                isPresented.toggle()
            } label: {
                HStack(spacing: 6) {
                    if let action = model.git.running {
                        StepRing(size: 13)
                        Text(action.runningTitle)
                        RunningTime(start: model.git.startedAt)
                    } else if let action = model.git.justDone {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(RunaColor.gitAdded)
                        Text(action.doneTitle)
                    } else {
                        ChangeStateDots(steps: [!model.document.isDirty, state.isCommitted, state.isPushed])
                        Text(state.title)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(RunaColor.brandTint, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help("Where your changes are now")
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                ChangeStatePanel(model: model, state: state) { isPresented = false }
            }
        }
    }
}

/// The seconds since the start, once it takes longer than a moment.
private struct RunningTime: View {
    let start: Date

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            let seconds = Int(context.date.timeIntervalSince(start))
            if seconds >= 2 {
                Text(Duration.seconds(seconds), format: .units(allowed: [.minutes, .seconds], width: .narrow))
                    .monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

extension GitModel.Action {
    fileprivate var runningTitle: LocalizedStringKey {
        switch self {
        case .commit: "Committing…"
        case .pull: "Pulling…"
        case .push: "Pushing…"
        case .fetch: "Checking the server…"
        case .abort: "Aborting the rebase…"
        }
    }

    fileprivate var doneTitle: LocalizedStringKey {
        switch self {
        case .commit: "Committed"
        case .pull: "Pulled"
        case .push: "Pushed"
        case .fetch: "Checked"
        case .abort: "Rebase aborted"
        }
    }
}

/// One dot for each step: full when it is done.
private struct ChangeStateDots: View {
    let steps: [Bool]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, isDone in
                Circle().fill(isDone ? RunaColor.gitAdded : .clear)
                    .strokeBorder(isDone ? RunaColor.gitAdded : RunaColor.accentEmber, lineWidth: 1.5)
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityHidden(true)
    }
}

extension ChangeState {
    var title: LocalizedStringKey {
        switch headline {
        case .operation(.rebase): "Rebase in progress"
        case .operation(.merge): "Merge in progress"
        case .notCommitted(let count): count == 1 ? "1 file not committed" : "\(count) files not committed"
        case .notPublished: "Branch only on this Mac"
        case .notPushed(let count): count == 1 ? "1 commit not pushed" : "\(count) commits not pushed"
        case .newOnServer(let count): count == 1 ? "1 new commit on the server" : "\(count) new commits on the server"
        case .upToDate: "All pushed"
        }
    }
}

/// The steps in a popover.
struct ChangeStatePanel: View {
    let model: AppModel
    let state: ChangeState
    let close: () -> Void

    var body: some View {
        ChangeSteps(model: model, state: state, close: close).padding(18).frame(width: 400, alignment: .leading)
    }
}

/// The steps of a change, in words for people who do not use git each day (container).
struct ChangeSteps: View {
    let model: AppModel
    let state: ChangeState
    let close: () -> Void
    @State private var look = ServerLook.never

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Where your changes are").font(.headline)
            step("Saved", isDone: !model.document.isDirty, saved) { EmptyView() }
            step("Committed", isDone: state.isCommitted, committed) {
                if !state.isCommitted { action("Commit…") { model.requestCommit(.init(url: $0)) } }
            }
            step("Pushed", isDone: state.isPushed, pushed) {
                if state.unpushed != 0 {
                    action(state.unpushed == nil ? "Publish" : "Push") { root in Task { await model.git.push(root) } }
                }
                if state.newOnServer > 0 { action("Pull") { root in Task { await model.git.pull(root) } } }
                action("Check for New Commits") { root in Task { await model.git.fetch(root) } }
            }
            if let place = model.currentPlace, let branch = place.worktree.branch,
                branch != model.defaultBranch(of: place.folder)
            {
                inMain(model.defaultBranch(of: place.folder), branch: branch)
            }
            lastLook.font(.callout).foregroundStyle(.secondary)
            Text("Runa commits, pushes and merges nothing by itself.").font(.callout).foregroundStyle(.secondary)
        }
        .task(
            id: LoadKey(
                root: model.currentRoot, status: model.currentStatus, running: model.git.running,
                looks: model.lastLookCount)
        ) {
            if let root = model.currentRoot { look = await model.git.lastLook(of: root) }
        }
    }

    private struct LoadKey: Equatable {
        let root: URL?
        let status: RepositoryStatus?
        let running: GitModel.Action?
        let looks: Int
    }

    private var saved: LocalizedStringKey {
        model.document.isDirty ? "Your last words are not in the file yet." : "Your text is in the file on this Mac."
    }

    private var committed: LocalizedStringKey {
        switch state.files {
        case 0: "Each change is part of a commit: a version with a message."
        case 1: "1 changed file is not part of a commit yet. A commit is a version with a message."
        default: "\(state.files) changed files are not part of a commit yet. A commit is a version with a message."
        }
    }

    private var pushed: LocalizedStringKey {
        switch state.unpushed {
        case nil: "This branch is only on this Mac. Others cannot see it."
        case 0?:
            state.newOnServer == 0
                ? "The server has all your commits. Others can see them."
                : state.newOnServer == 1
                    ? "The server has all your commits, and 1 new commit that you do not have."
                    : "The server has all your commits, and \(state.newOnServer) new commits that you do not have."
        case 1?: "1 commit is only on this Mac. Others cannot see it."
        case let count?: "\(count) commits are only on this Mac. Others cannot see them."
        }
    }

    /// New commits of others show only after a look at the server.
    private var lastLook: Text {
        switch look {
        case .never: Text("Runa did not look at the server yet.")
        case .worked(let date): Text("Last look at the server: \(date, format: .relative(presentation: .named))")
        case .failed(let date):
            Text(
                "The server did not answer \(date, format: .relative(presentation: .named)). New commits can be missing."
            )
        }
    }

    private func inMain(_ main: String, branch: String) -> some View {
        row(
            Image(systemName: "arrow.triangle.branch").foregroundStyle(RunaColor.brandPrimary),
            title: "On the branch \(branch)",
            text: "The branch is separate from \(main). Its changes come to \(main) when somebody merges it."
        ) {
            if let root = model.currentRoot { PullRequestButtons(model: model, root: root, willOpen: close) }
        }
    }

    private func step(
        _ title: LocalizedStringKey, isDone: Bool, _ text: LocalizedStringKey,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        row(
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(isDone ? RunaColor.gitAdded : RunaColor.accentEmber)
                .accessibilityLabel(isDone ? "Done" : "Open"),
            title: title, text: text, actions: actions)
    }

    private func row(
        _ symbol: some View, title: LocalizedStringKey, text: LocalizedStringKey,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            symbol.frame(width: 18)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.semibold)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack { actions() }
            }
        }
    }

    private func action(_ title: LocalizedStringKey, _ work: @escaping (URL) -> Void) -> some View {
        Button(title) {
            close()
            if let root = model.gitRoot { work(root) }
        }
        .disabled(model.gitRoot == nil)
    }
}
