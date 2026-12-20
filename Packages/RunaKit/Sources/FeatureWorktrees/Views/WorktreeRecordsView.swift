import DesignSystem
import RunaCore
import SwiftUI

/// Runa's worktrees in the settings (pure).
public struct WorktreeRecordsView: View {
    private let records: [WorktreeRecord]
    private let isWorking: Bool
    private let finished: [WorktreeRecord]
    private let look: () -> Void
    private let remove: () -> Void

    public init(
        records: [WorktreeRecord], finished: [WorktreeRecord], isWorking: Bool, look: @escaping () -> Void,
        remove: @escaping () -> Void
    ) {
        self.records = records
        self.isWorking = isWorking
        self.finished = finished
        self.look = look
        self.remove = remove
    }

    public var body: some View {
        if records.isEmpty { Text("Runa has no worktrees now.").foregroundStyle(.secondary) }
        ForEach(records) { record in
            LabeledContent {
                if finished.contains(record) { Text("Finished").foregroundStyle(RunaColor.gitAdded) }
                Text(record.lastUsed, format: .relative(presentation: .named)).help("Last used")
            } label: {
                Text(verbatim: record.repositoryURL.lastPathComponent + " › " + record.branch)
                Text(verbatim: record.purpose).lineLimit(1)
            }
            .help(record.path)
        }
        HStack {
            Spacer()
            if isWorking { ProgressView().controlSize(.small) }
            if finished.isEmpty {
                Button("Look for Finished Worktrees", action: look).disabled(records.isEmpty || isWorking)
                    .help("Finished: merged or empty, so nothing is lost")
            } else {
                Button("Remove Finished Worktrees", action: remove).disabled(isWorking)
            }
        }
    }
}

#Preview {
    Form {
        WorktreeRecordsView(
            records: [
                WorktreeRecord(
                    path: "/trees/runa/export", repository: "/code/runa", branch: "runa/export", startCommit: "1",
                    created: .now, lastUsed: .now.addingTimeInterval(-7200), purpose: "Export spec")
            ], finished: [], isWorking: false, look: {}, remove: {})
    }
    .formStyle(.grouped)
    .frame(width: 460)
}
