import DesignSystem
import SwiftUI

/// In place of a Claude session that ended with Runa (pure): where it was, *Continue* and *Close*.
struct RestoredSessionView: View {
    let title: String
    let directory: String
    let resume: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "arrow.clockwise.circle")
                .font(.largeTitle)
                .foregroundStyle(RunaColor.accentEmber)
            Text("This Claude session ended when Runa quit.")
                .font(.headline)
            Text(directory)
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            HStack {
                Button("Close", action: close)
                // No default key: Return in a field of the window must not start Claude.
                Button("Continue", action: resume)
                    .buttonStyle(.borderedProminent)
                    .help(
                        "Continues the last conversation in this folder. With more Claude tabs here, you choose the conversation."
                    )
            }
            .padding(.top, 4)
        }
        .foregroundStyle(RunaColor.terminalForeground)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RunaColor.terminalBackground, ignoresSafeAreaEdges: [])
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title): ended when Runa quit")
    }
}

#Preview {
    RestoredSessionView(
        title: "Claude · harbor", directory: "~/Library/Application Support/Runa/worktrees/harbor/offline-queue",
        resume: {}, close: {}
    )
    .frame(width: 700, height: 240)
}
