import DesignSystem
import SwiftUI

/// One turn (pure).
struct ChatMessageView: View {
    let message: ChatMessage
    let activity: AgentActivity?
    let isRunning: Bool
    let actions: ChatActions

    var body: some View {
        if message.role == .user {
            Text(verbatim: message.text).textSelection(.enabled)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .userCard(cornerRadius: 14)
                .contextMenu { copyButton }
                .padding(.leading, 32)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if !message.text.isEmpty { MarkdownView(text: message.text) }
                if isRunning { progress }
                if let problem = message.problem { problemView(problem) }
                if !message.changes.isEmpty { summary }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .claudeCard(cornerRadius: 14)
            .tint(RunaColor.brandPrimary)
            .contextMenu { copyButton }
            .environment(
                \.openURL,
                OpenURLAction { url in
                    actions.openLink(url.relativeString, message.root)
                    return .handled
                })
        }
    }

    private var copyButton: some View {
        Button("Copy") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(message.text, forType: .string)
        }
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.mini)
            Text(verbatim: activityText).lineLimit(1).truncationMode(.middle)
        }
        .font(.caption).foregroundStyle(.secondary)
    }

    private var activityText: String {
        let name = activity?.path.map { ($0 as NSString).lastPathComponent } ?? ""
        return switch activity?.kind {
        case .reading: String(localized: "Reads \(name)")
        case .writing: String(localized: "Writes \(name)")
        case .searching: String(localized: "Searches \(name)")
        case .other, nil: String(localized: "Works")
        }
    }

    private func problemView(_ problem: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(problem, systemImage: "exclamationmark.triangle").textSelection(.enabled)
            if problem.localizedCaseInsensitiveContains("login") || problem.localizedCaseInsensitiveContains("log in") {
                Button("Open Claude Code in the Terminal", action: actions.openTerminal)
            }
        }
        .font(.callout)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(message.changes) { change in
                Button {
                    actions.openLink(change.path, message.root)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: change.isNew ? "doc.badge.plus" : "doc.text")
                        Text(verbatim: change.path).lineLimit(1).truncationMode(.head)
                        if message.keptPaths.contains(change.path) {
                            Text("stays, it changed later").foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if message.isUndone {
                Text("Undone").foregroundStyle(.secondary)
            } else if !isRunning {
                HStack {
                    Button("Review Changes…") { actions.review(message) }
                    Button("Undo This Change") { actions.undo(message) }
                    if let discard = actions.discardWorktree(message) {
                        Button("Discard Worktree…", action: discard)
                    }
                }
                .controlSize(.small)
            }
        }
        .font(.callout)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RunaColor.surfacePrimary.opacity(0.7), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

#Preview {
    var answer = ChatMessage(
        role: .claude, task: .order, text: "The export now names **HTML** in [export.md](specs/export.md).",
        root: URL(fileURLWithPath: "/r"))
    answer.changes = [OrderChange(path: "specs/export.md", isNew: false, digest: "")]
    let actions = ChatActions(
        send: {}, openLink: { _, _ in }, review: { _ in }, undo: { _ in }, discardWorktree: { _ in nil },
        openTerminal: {})
    return VStack {
        ChatMessageView(
            message: ChatMessage(role: .user, task: .order, text: "Add HTML", root: URL(fileURLWithPath: "/r")),
            activity: nil, isRunning: false, actions: actions)
        ChatMessageView(message: answer, activity: nil, isRunning: false, actions: actions)
    }
    .padding().frame(width: 340)
}
