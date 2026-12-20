import DesignSystem
import RunaCore
import SwiftUI

/// Which files a commit takes (pure).
struct CommitSelection: Equatable {
    let markdown: [GitFileChange]
    let other: [GitFileChange]
    var ticked: Set<String>

    /// The changed Markdown files are ticked, everything else is not.
    init(changes: [GitFileChange]) {
        markdown = changes.filter(\.isMarkdown)
        other = changes.filter { !$0.isMarkdown }
        ticked = Set(markdown.filter { $0.state != .conflicted }.map(\.path))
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
    @Environment(\.dismiss) private var dismiss
    @State private var selection: CommitSelection?
    @State private var selected: String?
    @State private var diff = ""
    @State private var message = ""
    @State private var showsOther = false
    @State private var loadError: String?

    public init(root: URL, model: GitModel) {
        self.root = root
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            HSplitView {
                fileList.frame(minWidth: 220, idealWidth: 280, maxWidth: 420)
                DiffTextView(diff: diff).frame(minWidth: 360, maxWidth: .infinity)
            }
            Divider()
            footer
        }
        .frame(minWidth: 820, idealWidth: 960, minHeight: 520, idealHeight: 620)
        .task { await load() }
        .task(id: selected) { await loadDiff() }
    }

    private var fileList: some View {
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
            TextField("Message: the first line is the subject", text: $message, axis: .vertical)
                .lineLimit(2...6)
                .textFieldStyle(.roundedBorder)
            HStack {
                if let loadError { Text(loadError).foregroundStyle(RunaColor.accentEmber).lineLimit(2) }
                Spacer()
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
            selection = CommitSelection(changes: changes)
            selected = (selection?.markdown.first ?? selection?.other.first)?.path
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
            if andPush { await model.push(root) }
        }
    }
}
