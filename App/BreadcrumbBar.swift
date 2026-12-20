import DesignSystem
import FeatureEditor
import FeatureWorktrees
import RunaCore
import SwiftUI

/// Where the document is: repository, worktree and path. The worktree part is the switcher.
struct BreadcrumbBar: View {
    let model: AppModel
    let document: DocumentID
    @State private var counterparts: [String: AppModel.Counterpart] = [:]

    private struct CompareKey: Equatable {
        let document: DocumentID
        let worktrees: [Worktree]
        let isDirty: Bool
    }

    var body: some View {
        let place = model.library.location(of: document.root)
        let worktrees = place.flatMap { model.library.worktrees[$0.folder.id] }?.filter { !$0.isStale } ?? []
        HStack(spacing: 6) {
            if let place {
                Text(place.folder.name).fontWeight(.medium)
                if let worktree = place.worktree {
                    separator
                    menu(for: worktree, in: place.folder, all: worktrees)
                }
                separator
            }
            Text(document.path).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            Spacer(minLength: 8)
            if model.document.isLocked { Label("Locked", systemImage: "lock.fill").foregroundStyle(.secondary) }
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .task(id: CompareKey(document: document, worktrees: worktrees, isDirty: model.document.isDirty)) {
            let result = await model.counterparts(of: document)
            if !Task.isCancelled { counterparts = result }
        }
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
            if !worktree.isMain { Button("Remove Worktree…") { model.requestRemoval(of: worktree, in: folder) } }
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
                    created: { model.showNew($0) })
            }
            .sheet(item: $model.removal) { removal in
                RemoveWorktreeSheet(removal: removal, isWorking: model.worktrees.isWorking) { model.remove(removal) }
            }
            .sheet(item: $model.comparison) { ComparisonSheet(comparison: $0) }
            .alert(
                "Worktree",
                isPresented: Binding(
                    get: { model.worktrees.errorMessage != nil && model.newWorktree == nil && model.removal == nil },
                    set: { if !$0 { model.worktrees.errorMessage = nil } })
            ) {
                Button("OK") {}
            } message: {
                Text(model.worktrees.errorMessage ?? "")
            }
    }
}
