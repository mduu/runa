import DesignSystem
import FeatureClaude
import FeatureEditor
import FeatureWorktrees
import RunaCore
import SwiftUI

/// The right side: the outline or the chat.
struct InspectorPanel: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if model.chat.isInstalled {
                SectionTabBar(
                    items: [
                        SectionTabItem(
                            tab: AppModel.InspectorTab.outline, title: "Outline", symbol: "list.bullet.indent"),
                        SectionTabItem(tab: .claude, title: "Claude", symbol: "sparkles"),
                    ], selection: $model.inspectorTab
                )
                .padding(8)
                Divider()
            }
            if model.inspectorTab == .claude, model.chat.isInstalled {
                ClaudeInspector(model: model)
            } else {
                OutlineView(items: Outline.items(in: model.document.text)) { model.document.scroll(to: $0.range) }
                    .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RunaColor.surfaceSidebar)
    }
}

private struct ClaudeInspector: View {
    @Bindable var model: AppModel
    @AppStorage(AppSettings.claudeModel) private var modelName = ClaudeModels.standard

    var body: some View {
        if let repository = model.chatRepository {
            Text(verbatim: model.locationTitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                .truncationMode(.middle).padding(6)
            Divider()
            ChatPanel(
                model: model.chat, repository: repository, draft: $model.draft, modelName: $modelName,
                documentName: model.document.document?.name, selection: { model.document.selection()?.text },
                actions: ChatActions(
                    send: { model.sendChat() }, openLink: { model.openLink($0, root: $1) },
                    review: { model.review($0) }, undo: { model.undo($0) },
                    discardWorktree: { model.discardWorktree(of: $0) },
                    openTerminal: { if let root = model.currentRoot { model.terminal.openClaude(in: root) } }),
                place: { OrderPlaceView(model: model) }
            )
            .task(id: repository) { await model.loadDefaultBranch() }
        } else {
            ContentUnavailableView("No folder", systemImage: "folder", description: Text("Add a folder first."))
        }
    }
}

/// One line: where the next order works, with the choice to change it.
private struct OrderPlaceView: View {
    let model: AppModel

    var body: some View {
        if let place = model.currentPlace {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.branch").foregroundStyle(.secondary)
                Text(title(place.worktree)).lineLimit(2)
                Menu("Change") {
                    Button("In a New Worktree") { model.orderChoice = .newWorktree }
                    Button("Here on \(place.worktree.displayName)") { model.orderChoice = .here }
                    Picker("For This Repository", selection: Bindable(model).changePreference) {
                        Text("Runa Decides").tag(ChangeTargetPreference.ask)
                        Text("Always a Worktree").tag(ChangeTargetPreference.alwaysWorktree)
                        Text("Always Here").tag(ChangeTargetPreference.alwaysHere)
                    }
                }
                .menuStyle(.borderlessButton).fixedSize()
            }
        }
    }

    private func title(_ worktree: Worktree) -> LocalizedStringKey {
        switch model.orderTarget {
        case .here: "Here on \(worktree.displayName)"
        case .newWorktree:
            model.draft.text.isEmpty
                ? "In a new worktree" : "In a new worktree \(model.worktrees.branchPreview(model.draft.text))"
        case .ask: "Runa asks where"
        }
    }
}

/// Above a document that Claude changed, until the user accepts or commits it.
struct ClaudeChangeBar: View {
    let model: AppModel
    let document: DocumentID

    var body: some View {
        if model.chat.isMarked(document.path, in: document.root) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(AIAccent.outline)
                Text("Claude changed this file.")
                Spacer(minLength: 12)
                if let order = model.chat.lastOrder(for: document.path, in: document.root) {
                    Button("Show Changes") { model.showChanges(of: order, path: document.path) }
                }
                Button("Accept") { model.chat.accept([document.path], in: document.root) }
                    .help("Remove the mark. The file stays as it is.")
            }
            .font(.callout).padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8)
            .claudeCard()
            .padding(.horizontal, 12).padding(.vertical, 6)
        }
    }
}

/// The sheet and the proposal of the writing tools.
struct ClaudeOverlays: ViewModifier {
    @Bindable var model: AppModel

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ProposalPanel(model: model.proposals, modelName: model.claudeModel) { model.acceptProposal() }
            }
            .onChange(of: model.document.text) { model.dropStaleProposal() }
            .onChange(of: model.document.document) { model.dropStaleProposal() }
            .onChange(of: model.currentRoot) { model.orderChoice = nil }
            .sheet(item: $model.orderQuestion) { question in
                ChangeTargetSheet(
                    reason: question.doubt.reason(document: question.document, branch: question.branch),
                    here: question.branch
                ) { model.answer($0, remember: $1) }
            }
    }
}
