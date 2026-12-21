import DesignSystem
import FeatureEditor
import FeatureWorktrees
import RunaCore
import SwiftUI

/// Where the document is: repository, worktree and path. The worktree part is the switcher.
struct BreadcrumbBar: View {
    let model: AppModel
    let root: URL
    /// `nil` on the page of a working copy.
    let document: DocumentID?
    @State private var counterparts: [String: AppModel.Counterpart] = [:]
    /// The repository on the web.
    @State private var page: URL?
    @Environment(\.openURL) private var openURL

    private var isOnGitHub: Bool { page?.host()?.hasSuffix("github.com") == true }

    private struct CompareKey: Equatable {
        let document: DocumentID?
        let worktrees: [Worktree]
        let isDirty: Bool
    }

    private var folder: String { ((document?.path ?? "") as NSString).deletingLastPathComponent }

    var body: some View {
        let place = model.library.location(of: root)
        let worktrees = place.flatMap { model.library.worktrees[$0.folder.id] }?.filter { !$0.isStale } ?? []
        HStack(spacing: 6) {
            if let place {
                Text(place.folder.name).fontWeight(.medium)
                if let page {
                    Button(isOnGitHub ? "Open on GitHub" : "Open in the Browser", systemImage: "arrow.up.right") {
                        openURL(page)
                    }
                    .buttonStyle(BreadcrumbButtonStyle())
                    .help(Text(verbatim: page.absoluteString))
                }
                if let worktree = place.worktree {
                    separator
                    menu(for: worktree, in: place.folder, all: worktrees)
                    if let branch = worktree.branch { CopyButton(text: branch) }
                }
            }
            // The name of the file stands in the title of the window.
            if !folder.isEmpty {
                separator
                Text(verbatim: folder).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer(minLength: 8)
            if model.document.isLocked { Label("Locked", systemImage: "lock.fill").foregroundStyle(.secondary) }
            if model.git.running != nil {
                Button("Stop", systemImage: "stop.circle") { model.git.cancel() }
                    .buttonStyle(BreadcrumbButtonStyle()).help("Stop git")
            }
            ChangeStateButton(model: model)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .task(id: root) { page = place?.worktree == nil ? nil : await model.git.webPage(of: root) }
        .task(id: CompareKey(document: document, worktrees: worktrees, isDirty: model.document.isDirty)) {
            let result = await counterparts(of: document)
            if !Task.isCancelled { counterparts = result }
        }
    }

    private func counterparts(of document: DocumentID?) async -> [String: AppModel.Counterpart] {
        guard let document else { return [:] }
        return await model.counterparts(of: document)
    }

    private func menu(for worktree: Worktree, in folder: LibraryFolder, all: [Worktree]) -> some View {
        Menu {
            ForEach(all) { other in
                Button {
                    model.switchWorktree(other, in: folder)
                } label: {
                    if other.id == worktree.id { Image(systemName: "checkmark") }
                    Text(verbatim: other.displayName)
                    if let note = note(on: other) { Text(note) }
                }
                .disabled(other.id == worktree.id)
            }
            let different = all.filter { counterparts[$0.id] == .differs }
            if !different.isEmpty {
                Menu("Compare with") {
                    ForEach(different) { other in Button(other.displayName) { model.compare(with: other) } }
                }
            }
            Divider()
            Button("New Worktree…") { model.requestNewWorktree(in: folder) }
            if !worktree.isMain, let main = model.mainWorktree {
                Button("Copy Changes to \(main.displayName)…") { model.requestBring() }
                Button("Remove Worktree…") { model.requestRemoval(of: worktree, in: folder) }
            }
        } label: {
            Label(worktree.displayName, systemImage: worktree.symbol)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 4)
        .background(
            model.worktrees.record(for: worktree.url) == nil ? .clear : RunaColor.brandTint,
            in: RoundedRectangle(cornerRadius: 5)
        )
        .help("Switch the worktree (⌥⌘W)")
    }

    private func note(on worktree: Worktree) -> LocalizedStringKey? {
        switch counterparts[worktree.id] {
        case .differs: "This file is different there"
        case .missing: "This file is not there"
        case .same, nil: nil
        }
    }

    private var separator: some View {
        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
    }
}

/// A small symbol between the names.
private struct BreadcrumbButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Look(configuration: configuration) }

    private struct Look: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label.labelStyle(.iconOnly).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isHovered ? RunaColor.brandPrimary : .secondary)
                .frame(width: 20, height: 20)
                .background(RunaColor.brandTint.opacity(isHovered ? 1 : 0), in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }
    }
}

/// Copies a text, and says so for a moment.
struct CopyButton: View {
    let text: String
    var title: LocalizedStringKey = "Copy the branch name"
    @State private var didCopy = false

    var body: some View {
        Button(didCopy ? "Copied" : title, systemImage: didCopy ? "checkmark" : "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            didCopy = true
        }
        .buttonStyle(BreadcrumbButtonStyle())
        .help(didCopy ? "Copied" : title)
        .task(id: didCopy) {
            guard didCopy else { return }
            try? await Task.sleep(for: .seconds(1.2))
            didCopy = false
        }
    }
}

/// Says that the window shows a worktree, and how to leave it. On the main working copy, it says what arrived.
struct WorktreeBar: View {
    let model: AppModel
    private var isProtected: Bool { model.currentPlace.map { model.isProtected($0.folder) } ?? false }

    var body: some View {
        if let main = model.mainWorktree {
            bar(symbol: "arrow.triangle.branch") {
                if isProtected {
                    Text(
                        "This is a separate copy (worktree). **\(main.displayName)** takes changes only through a branch."
                    )
                } else {
                    Text("This is a separate copy (worktree). Its changes are not in **\(main.displayName)**.")
                }
            } actions: {
                Button("Show \(main.displayName)", systemImage: "house") { model.backToMain() }
                    .help("Go to \(main.displayName). Your changes stay in this worktree.")
                if isProtected || model.currentRoot.flatMap(model.knownPullRequest) != nil {
                    if let root = model.currentRoot { PullRequestButtons(model: model, root: root) }
                } else {
                    Button("Copy Changes to \(main.displayName)…") { model.requestBring() }
                        .help("Puts the changes into \(main.displayName), without a commit. You see the files first.")
                }
            }
        } else if let arrival = model.arrival, arrival.root == model.currentRoot {
            bar(symbol: "tray.and.arrow.down") {
                Text("The changes of **\(arrival.source.displayName)** are here now. They are not committed.")
            } actions: {
                Button("Commit…") { model.requestCommit(.init(url: arrival.root)) }
                Button("Close") { model.arrival = nil }
            }
        }
    }

    private func bar(
        symbol: String, @ViewBuilder text: () -> some View, @ViewBuilder actions: () -> some View
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(RunaColor.brandPrimary)
            text().lineLimit(2)
            Spacer(minLength: 12)
            actions()
        }
        .font(.callout)
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 6)
        .background(RunaColor.brandTint)
        .overlay(alignment: .bottom) { Rectangle().fill(RunaColor.brandPrimary.opacity(0.35)).frame(height: 1) }
    }
}

/// Asks before Runa removes its finished worktrees, or tells what Runa tidied up by itself.
struct FinishedWorktreesBar: View {
    let model: WorktreesModel

    var body: some View {
        let finished = model.finished
        if !model.tidied.isEmpty {
            BannerView(symbol: "checkmark.circle", message: tidiedMessage(model.tidied)) {
                Button("OK") { model.dismissTidied() }
            }
        }
        if !finished.isEmpty {
            BannerView(symbol: "checkmark.circle", message: message(finished.map(\.branch))) {
                if model.isWorking { StepRing(size: 16) }
                Button("Keep") { model.keep(finished) }.help("Runa does not ask again")
                Button(finished.count == 1 ? "Remove Worktree" : "Remove Worktrees") {
                    Task { await model.removeFinished(finished) }
                }
                .disabled(model.isWorking)
            }
        }
    }

    private func tidiedMessage(_ tidied: WorktreesModel.Tidied) -> LocalizedStringKey {
        let worktrees = tidied.worktrees.formatted(.list(type: .and))
        let branches = tidied.branches.formatted(.list(type: .and))
        if tidied.branches.isEmpty { return "Runa removed finished worktrees: \(worktrees). Nothing is lost." }
        if tidied.worktrees.isEmpty {
            return "Runa removed branches that are merged and gone on the server: \(branches). Nothing is lost."
        }
        return "Runa removed finished worktrees (\(worktrees)) and merged branches (\(branches)). Nothing is lost."
    }

    private func message(_ branches: [String]) -> LocalizedStringKey {
        let names = branches.formatted(.list(type: .and))
        return branches.count == 1
            ? "This worktree is finished: \(names). Nothing is lost without it."
            : "These worktrees are finished: \(names). Nothing is lost without them."
    }
}

struct ComparisonSheet: View {
    let comparison: Comparison

    var body: some View {
        CompareSheet(
            path: comparison.path, text: comparison.text, place: comparison.place, other: comparison.other,
            otherPlace: comparison.otherPlace)
    }
}

/// The sheets for new, compared and removed worktrees.
struct WorktreeSheets: ViewModifier {
    @Bindable var model: AppModel

    func body(content: Content) -> some View {
        content
            .sheet(item: $model.newWorktree) { request in
                NewWorktreeSheet(
                    start: request.start, repository: request.folder.url, model: model.worktrees,
                    created: { model.showNew($0) }
                )
                .presentationBackground(RunaColor.surfacePrimary)
            }
            .sheet(item: $model.removal) { removal in
                RemoveWorktreeSheet(removal: removal, isWorking: model.worktrees.isWorking) { model.remove(removal) }
                    .presentationBackground(RunaColor.surfacePrimary)
            }
            .sheet(item: $model.bringPlan) { plan in
                BringSheet(plan: plan, isWorking: model.worktrees.isWorking) { model.bring(plan) }
                    .presentationBackground(RunaColor.surfacePrimary)
            }
            .sheet(item: $model.comparison) { ComparisonSheet(comparison: $0) }
            .alert(
                "Worktree",
                isPresented: Binding(
                    get: {
                        model.worktrees.errorMessage != nil && model.newWorktree == nil && model.removal == nil
                            && model.bringPlan == nil
                    },
                    set: { if !$0 { model.worktrees.errorMessage = nil } })
            ) {
                Button("OK") {}
            } message: {
                Text(model.worktrees.errorMessage ?? "")
            }
    }
}
