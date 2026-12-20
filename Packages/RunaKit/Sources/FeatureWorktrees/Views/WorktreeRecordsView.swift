import RunaCore
import SwiftUI

/// Runa's worktrees in the settings (pure).
public struct WorktreeRecordsView: View {
    private let records: [WorktreeRecord]
    private let isWorking: Bool
    private let cleanUp: () -> Void

    public init(records: [WorktreeRecord], isWorking: Bool, cleanUp: @escaping () -> Void) {
        self.records = records
        self.isWorking = isWorking
        self.cleanUp = cleanUp
    }

    public var body: some View {
        if records.isEmpty { Text("Runa has no worktrees now.").foregroundStyle(.secondary) }
        ForEach(records) { record in
            LabeledContent {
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
            Button("Clean Up Now", action: cleanUp).disabled(records.isEmpty || isWorking)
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
            ], isWorking: false, cleanUp: {})
    }
    .formStyle(.grouped)
    .frame(width: 460)
}
