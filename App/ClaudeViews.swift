import DesignSystem
import FeatureClaude
import FeatureEditor
import FeatureGit
import FeatureWorktrees
import RunaCore
import SwiftUI

/// The right side: the outline, the history or the chat.
struct InspectorPanel<Claude: View>: View {
    let model: any DocumentWindow
    @ViewBuilder let claude: Claude

    private var items: [SectionTabItem<InspectorTab>] {
        var items = [SectionTabItem(tab: InspectorTab.outline, title: "Outline", symbol: "list.bullet.indent")]
        if model.history.isAvailable {
            items.append(SectionTabItem(tab: .history, title: "History", symbol: "clock.arrow.circlepath"))
        }
        if model.chat.isInstalled { items.append(SectionTabItem(tab: .claude, title: "Claude", symbol: "sparkles")) }
        return items
    }

    /// A file without a history shows its outline.
    private var tab: InspectorTab { items.contains { $0.tab == model.inspectorTab } ? model.inspectorTab : .outline }

    var body: some View {
        VStack(spacing: 0) {
            if items.count > 1 {
                SectionTabBar(items: items, selection: Binding(get: { tab }, set: { model.inspectorTab = $0 }))
                    .padding(8)
                Divider()
            }
            switch tab {
            case .claude: claude
            case .history: HistoryPanel(model: model.history)
            case .outline:
                OutlineView(items: Outline.items(in: model.document.text), place: model.document.place) {
                    model.document.scroll(to: $0.range)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RunaColor.surfaceSidebar)
    }
}

struct ClaudeInspector: View {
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
                        ChangeTargetOptions()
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

struct ChangeTargetOptions: View {
    var body: some View {
        Text("Runa Decides").tag(ChangeTargetPreference.ask)
        Text("Always a Worktree").tag(ChangeTargetPreference.alwaysWorktree)
        Text("Always Here").tag(ChangeTargetPreference.alwaysHere)
    }
}

/// Above a document that Claude changed, until the user accepts or commits it.
struct ClaudeChangeBar: View {
    let model: any DocumentWindow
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
            .task(id: model.chat.lastOrder(for: document.path, in: document.root)?.id) { await model.markChanges() }
            .onDisappear { model.document.textBeforeClaude = nil }
            .id(document)
        }
    }
}

/// The proposal of the writing tools.
struct ProposalOverlay: ViewModifier {
    let model: any DocumentWindow

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ProposalPanel(model: model.proposals, modelName: model.writingModel) { model.acceptProposal() }
            }
            .onChange(of: model.document.text) { model.dropStaleProposal() }
            .onChange(of: model.document.document) { model.dropStaleProposal() }
    }
}

/// The proposal, and the question where an order goes.
struct ClaudeOverlays: ViewModifier {
    @Bindable var model: AppModel

    func body(content: Content) -> some View {
        content
            .modifier(ProposalOverlay(model: model))
            .onChange(of: model.currentRoot) { model.orderChoice = nil }
            .sheet(item: $model.orderQuestion) { question in
                ChangeTargetSheet(
                    reason: question.doubt.reason(document: question.document, branch: question.branch),
                    here: question.branch
                ) { model.answer($0, remember: $1) }
            }
    }
}
