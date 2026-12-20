import DesignSystem
import SwiftUI

/// Asks before Runa makes a worktree, because the branch takes no direct changes. The user can change the name.
struct ProtectedBranchSheet: View {
    let question: AppModel.ProtectedQuestion
    let preview: (String) -> String
    let answer: (AppModel.ProtectedAnswer) -> Void
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(question.branch) takes no direct changes").font(.headline)
            VStack(alignment: .leading, spacing: 4) { reason }.fixedSize(horizontal: false, vertical: true)
            TextField("Name of the new worktree", text: $name).onSubmit(create)
            HStack(spacing: 8) {
                Text("Branch").foregroundStyle(.secondary)
                Text(verbatim: isEmpty ? "runa/…" : preview(name)).monospaced()
            }
            .font(.callout)
            if let existing = question.existing {
                Button("Use \(existing.branch)", systemImage: "arrow.triangle.branch") { answer(.existing(existing)) }
                    .help("Your last changes are in this worktree")
            }
            buttons
        }
        .padding(20)
        .frame(width: 460)
        .presentationBackground(RunaColor.surfacePrimary)
        .onAppear { name = question.suggestion }
    }

    @ViewBuilder private var reason: some View {
        switch question.kind {
        case .edit(let file):
            Text("Your change to \(file) needs a branch of its own. Runa makes a worktree for it and opens it.")
        case .newFile(let file):
            Text("The new file \(file) needs a branch of its own. Runa makes a worktree for it and opens it.")
        case .commit(let files):
            Text("Runa moves these files to a new worktree: \(files.formatted(.list(type: .and))).")
            Text("In \(question.branch) they go back to the last commit.")
        case .push(let message):
            Text("The server refused the push. Runa can move your commits to a new worktree and push them there.")
            Text("\(question.branch) then has the state of the server again.")
            ScrollView { Text(verbatim: message).font(.caption.monospaced()).textSelection(.enabled) }
                .frame(maxHeight: 90).foregroundStyle(.secondary)
        }
    }

    private var buttons: some View {
        HStack {
            Spacer()
            switch question.kind {
            case .edit, .newFile:
                Button("Stay on \(question.branch)", role: .cancel) { answer(.stay) }
                    .keyboardShortcut(.cancelAction)
                    .help("Runa does not ask again until you quit it")
                createButton("Create Worktree")
            case .commit:
                Button("Cancel", role: .cancel) { answer(.cancel) }.keyboardShortcut(.cancelAction)
                Button("Commit on \(question.branch)…") { answer(.stay) }
                createButton("Move to Worktree…")
            case .push:
                Button("Cancel", role: .cancel) { answer(.cancel) }.keyboardShortcut(.cancelAction)
                createButton("Move and Push")
            }
        }
    }

    private func createButton(_ title: LocalizedStringKey) -> some View {
        Button(title, action: create).keyboardShortcut(.defaultAction).disabled(isEmpty)
    }

    private var isEmpty: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func create() {
        if !isEmpty { answer(.branch(name)) }
    }
}

#Preview {
    ProtectedBranchSheet(
        question: .init(branch: "main", kind: .edit(file: "specs/roadmap.md"), suggestion: "edit roadmap"),
        preview: { "runa/" + $0.replacing(" ", with: "-") }, answer: { _ in })
}
