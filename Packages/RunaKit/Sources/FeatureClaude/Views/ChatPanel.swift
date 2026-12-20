import DesignSystem
import SwiftUI

/// What the chat asks the app to do.
public struct ChatActions {
    public var send: () -> Void
    public var openLink: (String, URL) -> Void
    public var review: (ChatMessage) -> Void
    public var undo: (ChatMessage) -> Void
    /// `nil` when the turn did not run in a worktree of Runa's.
    public var discardWorktree: (ChatMessage) -> (() -> Void)?
    public var openTerminal: () -> Void

    public init(
        send: @escaping () -> Void, openLink: @escaping (String, URL) -> Void,
        review: @escaping (ChatMessage) -> Void, undo: @escaping (ChatMessage) -> Void,
        discardWorktree: @escaping (ChatMessage) -> (() -> Void)?, openTerminal: @escaping () -> Void
    ) {
        self.send = send
        self.openLink = openLink
        self.review = review
        self.undo = undo
        self.discardWorktree = discardWorktree
        self.openTerminal = openTerminal
    }
}

/// A message before it is sent.
public struct ChatDraft: Equatable {
    public var text = ""
    public var task = AgentTask.question
    public var includesDocument = true
    public var selection: String?

    public init() {}
}

/// The conversation with Claude about one repository or one file (container).
public struct ChatPanel<Place: View>: View {
    private let model: ChatModel
    private let repository: URL
    private let documentName: String?
    private let isSingleFile: Bool
    private let selection: () -> String?
    private let actions: ChatActions
    private let place: Place
    @Binding private var draft: ChatDraft
    @Binding private var modelName: String
    @State private var asksToDelete = false
    @FocusState private var isFocused: Bool

    public init(
        model: ChatModel, repository: URL, draft: Binding<ChatDraft>, modelName: Binding<String>,
        documentName: String?, isSingleFile: Bool = false, selection: @escaping () -> String?, actions: ChatActions,
        @ViewBuilder place: () -> Place
    ) {
        self.model = model
        self.repository = repository
        _draft = draft
        _modelName = modelName
        self.documentName = documentName
        self.isSingleFile = isSingleFile
        self.selection = selection
        self.actions = actions
        self.place = place()
    }

    private var isRunning: Bool { model.running?.repository == repository.path }

    public var body: some View {
        VStack(spacing: 0) {
            conversation.frame(maxHeight: .infinity)
            composer
        }
    }

    @ViewBuilder private var conversation: some View {
        let messages = model.messages(of: repository)
        if messages.isEmpty {
            ContentUnavailableView(
                "Ask Claude", systemImage: "sparkles",
                description: Text(
                    isSingleFile
                        ? "Ask about this file, or let Claude change it."
                        : "Ask about this repository, or let Claude change its Markdown files."))
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(messages) { message in
                            let isActive = isRunning && message.id == messages.last?.id
                            ChatMessageView(
                                message: message, activity: isActive ? model.activity : nil, isRunning: isActive,
                                actions: actions
                            )
                            .id(message.id)
                        }
                    }
                    .padding(12)
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: messages.last?.text) {
                    if let id = messages.last?.id { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            chips
            TextField(
                draft.task == .order ? "What should Claude change?" : "What do you want to know?", text: $draft.text,
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .lineLimit(2...8)
            .padding(10)
            .focused($isFocused)
            .userField(isFocused: isFocused)
            .onKeyPress(.return, phases: .down) { press in
                guard press.modifiers.isEmpty else { return .ignored }
                send()
                return .handled
            }
            if draft.task == .order { place.font(.callout) }
            controls
        }
        .padding(12)
    }

    private var chips: some View {
        HStack(spacing: 6) {
            if let documentName, draft.includesDocument {
                chip(documentName, symbol: "doc.text") { draft.includesDocument = false }
            }
            if let text = draft.selection {
                chip(String(localized: "Selection, \(text.count) characters"), symbol: "text.quote") {
                    draft.selection = nil
                }
            }
            Menu("Add", systemImage: "plus") {
                if let documentName, !draft.includesDocument {
                    Button(documentName) { draft.includesDocument = true }
                }
                Button("Selection") { draft.selection = selection() }
            }
            .labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Add what Claude should look at")
        }
        .font(.caption)
    }

    private func chip(_ title: String, symbol: String, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            Text(verbatim: title).lineLimit(1).truncationMode(.middle)
            Button("Remove", systemImage: "xmark", action: remove).labelStyle(.iconOnly).buttonStyle(.plain)
        }
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(RunaColor.brandTint, in: Capsule())
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Picker("Kind", selection: $draft.task) {
                Text("Ask").tag(AgentTask.question)
                Text("Change").tag(AgentTask.order)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .help(
                isSingleFile
                    ? "Ask: Claude answers and changes nothing. Change: Claude edits this file."
                    : "Ask: Claude answers and changes nothing. Change: Claude edits Markdown files.")
            Menu {
                Picker("Model", selection: $modelName) {
                    ForEach(ClaudeModels.all, id: \.self) { Text(verbatim: $0.capitalized).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Text(verbatim: modelName.capitalized)
            }
            .menuStyle(.borderlessButton).fixedSize()
            Spacer(minLength: 0)
            if !isRunning, !model.messages(of: repository).isEmpty {
                Button("Delete Chat…", systemImage: "trash") { asksToDelete = true }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Delete this chat and start a new one")
                    .confirmationDialog("Delete this chat?", isPresented: $asksToDelete) {
                        Button("Delete Chat", role: .destructive) { model.clear(repository) }
                    } message: {
                        Text("You cannot undo its changes after that. Your files stay as they are.")
                    }
            }
            if isRunning {
                Button("Stop", systemImage: "stop.fill") { model.stop() }
            } else {
                Button("Send", systemImage: "arrow.up", action: send).labelStyle(.iconOnly)
                    .buttonStyle(SendButtonStyle()).disabled(!canSend)
                    .help(model.running == nil ? "Send (⏎)" : "Claude works on a different request now")
            }
        }
        .controlSize(.small)
    }

    private var canSend: Bool {
        model.running == nil && !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send() { if canSend { actions.send() } }
}

/// The short names that the CLI knows. Each means the latest model of its kind.
public enum ClaudeModels {
    public static let all = ["haiku", "sonnet", "opus", "fable"]
    /// For the chat: answers and changes to specs need care.
    public static let standard = "opus"
    /// For short texts: quick, and it uses less of the limits.
    public static let writing = "sonnet"
}
