import DesignSystem
import RunaCore
import SwiftUI

/// Asks what a new worktree is for (container).
public struct NewWorktreeSheet: View {
    private let start: Worktree
    private let repository: URL
    private let model: WorktreesModel
    private let created: (WorktreeRecord) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var purpose = ""

    public init(
        start: Worktree, repository: URL, model: WorktreesModel, created: @escaping (WorktreeRecord) -> Void
    ) {
        self.start = start
        self.repository = repository
        self.model = model
        self.created = created
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Worktree").font(.headline)
            TextField("What is it for?", text: $purpose).onSubmit(submit)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 4) {
                GridRow {
                    Text("Branch").foregroundStyle(.secondary)
                    Text(verbatim: isEmpty ? "runa/…" : model.branchPreview(purpose)).monospaced()
                }
                GridRow {
                    Text("Starts at").foregroundStyle(.secondary)
                    Text(verbatim: start.displayName).monospaced()
                }
            }
            Text(
                "Uncommitted changes stay where they are. Runa removes the worktree after its branch is merged and pushed."
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if model.isWorking { StepRing(size: 16) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create", action: submit).keyboardShortcut(.defaultAction).disabled(isEmpty || model.isWorking)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private var isEmpty: Bool { purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func submit() {
        guard !isEmpty else { return }
        Task {
            let record = await model.create(for: purpose, from: start.url, repository: repository)
            dismiss()
            if let record { created(record) }
        }
    }
}
