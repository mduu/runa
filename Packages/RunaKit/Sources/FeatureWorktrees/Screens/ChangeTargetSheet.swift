import SwiftUI

extension ChangeTarget.Doubt {
    /// Why Runa asks, in one sentence.
    public func reason(document: String?, branch: String) -> String {
        switch self {
        case .session: String(localized: "A terminal tab or an order runs on \(branch).")
        case .concernedFiles:
            String(
                localized:
                    "\(document ?? "") has uncommitted changes. A new worktree starts without them.")
        case .otherFiles: String(localized: "\(branch) has uncommitted changes in other files.")
        case .detached: String(localized: "The working copy is on no branch.")
        }
    }
}

/// Asks where a change goes (container for the tick).
public struct ChangeTargetSheet: View {
    private let reason: String
    private let here: String
    private let choose: (ChangeTarget, _ remember: Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var remembers = false

    public init(reason: String, here: String, choose: @escaping (ChangeTarget, _ remember: Bool) -> Void) {
        self.reason = reason
        self.here = here
        self.choose = choose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where should this change go?").font(.headline)
            Text(verbatim: reason).fixedSize(horizontal: false, vertical: true)
            Toggle("Remember for this repository", isOn: $remembers)
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Here on \(here)") { finish(.here) }
                Button("New Worktree") { finish(.newWorktree) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func finish(_ target: ChangeTarget) {
        dismiss()
        choose(target, remembers)
    }
}
