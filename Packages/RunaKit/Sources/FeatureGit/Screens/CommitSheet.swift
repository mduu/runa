import DesignSystem
import RunaCore
import SwiftUI

/// Which files a commit takes (pure).
struct CommitSelection: Equatable {
    let markdown: [GitFileChange]
    let other: [GitFileChange]
    var ticked: Set<String>

    /// The changed Markdown files are ticked, everything else is not.
    /// `only`: tick just these of them.
    init(changes: [GitFileChange], only: Set<String>? = nil) {
        markdown = changes.filter(\.isMarkdown)
        other = changes.filter { !$0.isMarkdown }
        ticked = Set(markdown.filter { $0.state != .conflicted && only?.contains($0.path) != false }.map(\.path))
    }

    var chosen: [GitFileChange] { (markdown + other).filter { ticked.contains($0.path) } }

    func canCommit(message: String) -> Bool {
        !chosen.isEmpty && !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// The commit sheet: changed files, the change of the selected file, the message (container).
public struct CommitSheet: View {
    private let root: URL
    private let model: GitModel
    private let only: Set<String>?
    private let draft: ((String) async throws -> String)?
    @Environment(\.dismiss) private var dismiss
    @State private var selection: CommitSelection?
    @State private var selected: String?
    @State private var diff = ""
    @State private var message = ""
    @State private var showsOther = false
    @State private var loadError: String?
    /// The message that Claude wrote, until the user edits it.
    @State private var drafted: String?
    @FocusState private var isMessageFocused: Bool
    @State private var drafting: Task<Void, Never>?

    /// `only`: the files to tick. `draft`: writes a message for a diff, `nil` without Claude Code.
    public init(
        root: URL, model: GitModel, only: Set<String>? = nil, draft: ((String) async throws -> String)? = nil
    ) {
        self.only = only
        self.draft = draft
        self.root = root
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            HSplitView {
                fileList.frame(minWidth: 220, idealWidth: 260, maxWidth: 320)
                DiffTextView(diff: diff).frame(minWidth: 360, maxWidth: .infinity)
            }
            Divider()
            footer
        }
        .background(RunaColor.surfacePrimary)
        .frame(minWidth: 820, idealWidth: 960, minHeight: 520, idealHeight: 620)
        .task { await load() }
        .task(id: selected) { await loadDiff() }
        .onDisappear { drafting?.cancel() }
    }

    private var fileList: some View {
        files.scrollContentBackground(.hidden).background(RunaColor.surfaceSidebar)
    }

    private var files: some View {
        List(selection: $selected) {
            if let selection {
                Section("Markdown") {
                    if selection.markdown.isEmpty { Text("No changed Markdown files").foregroundStyle(.secondary) }
                    ForEach(selection.markdown) { row($0) }
                }
                if !selection.other.isEmpty {
                    DisclosureGroup("Other changes (\(selection.other.count))", isExpanded: $showsOther) {
                        ForEach(selection.other) { row($0) }
                    }
                }
            }
        }
    }

    private func row(_ change: GitFileChange) -> some View {
        Toggle(isOn: ticked(change.path)) {
            HStack {
                Text(change.path).lineLimit(1).truncationMode(.head)
                Spacer(minLength: 4)
                Text(verbatim: change.state.letter).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }
        .disabled(change.state == .conflicted)
        .help(change.path)
        .tag(change.path)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                messageField
                if draft != nil { draftButton }
            }
            HStack {
                if isDraft { Text("Written by Claude").foregroundStyle(.secondary) }
                if let loadError { Text(loadError).foregroundStyle(RunaColor.accentEmber).lineLimit(2) }
                Spacer()
                if model.running != nil { StepRing(size: 16) }
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Commit and Push") { commit(andPush: true) }.disabled(!canCommit)
                Button("Commit") { commit(andPush: false) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canCommit)
            }
        }
        .padding(14)
    }

    /// The user's words have the user accent, a draft by Claude the AI accent until the first edit.
    private var messageField: some View {
        let field = TextField("Message: the first line is the subject", text: $message, axis: .vertical)
            .textFieldStyle(.plain).lineLimit(2...6).padding(10).focused($isMessageFocused)
        return field.background {
            // One field for both looks, so that the first edit does not lose the focus.
            if isDraft {
                Color.clear.claudeCard(cornerRadius: 10)
            } else {
                Color.clear.userField(isFocused: isMessageFocused)
            }
        }
    }

    private var isDraft: Bool { drafted != nil && drafted == message }

    @ViewBuilder private var draftButton: some View {
        if drafting != nil {
            Button("Stop", systemImage: "stop.circle") { drafting?.cancel() }
        } else {
            Button("Draft", systemImage: "sparkles") { writeDraft() }
                .help("Claude writes a message for the ticked files")
                .disabled(selection?.chosen.isEmpty != false)
        }
    }

    private func writeDraft() {
        guard let draft, let chosen = selection?.chosen else { return }
        let previous = message
        drafting = Task {
            defer { drafting = nil }
            do {
                var parts: [String] = []
                for change in chosen {
                    let text = try await model.service.diff(of: change, in: root)
                    parts.append("\(change.state.rawValue): \(change.path)\n\(text)")
                }
                let text = try await draft(parts.joined(separator: "\n\n"))
                // What the user typed meanwhile stays.
                guard !Task.isCancelled, message == previous else { return }
                message = text
                drafted = text
            } catch {
                if !Task.isCancelled { loadError = error.localizedDescription }
            }
        }
    }

    private var canCommit: Bool {
        model.running == nil && selection?.canCommit(message: message) == true
    }

    private func ticked(_ path: String) -> Binding<Bool> {
        Binding(
            get: { selection?.ticked.contains(path) == true },
            set: { isOn in
                if isOn { selection?.ticked.insert(path) } else { selection?.ticked.remove(path) }
            })
    }

    private func load() async {
        await model.beforeAction()
        do {
            let changes = try await model.service.status(of: root).changes
            selection = CommitSelection(changes: changes, only: only)
            selected =
                (selection?.markdown.first { only?.contains($0.path) != false } ?? selection?.markdown.first
                ?? selection?.other.first)?.path
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func loadDiff() async {
        guard let selection, let change = (selection.markdown + selection.other).first(where: { $0.path == selected })
        else {
            diff = ""
            return
        }
        let text = (try? await model.service.diff(of: change, in: root)) ?? ""
        if !Task.isCancelled { diff = text }
    }

    private func commit(andPush: Bool) {
        guard let selection else { return }
        Task {
            guard await model.commit(selection.chosen, message: message, in: root) else { return }
            dismiss()
            if andPush { await model.push(root, isDecided: true) }
        }
    }
}
