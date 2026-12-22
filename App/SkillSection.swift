import FeatureClaude
import SwiftUI

/// The settings for the `runa` command and its Claude Code skill.
struct SkillSection: View {
    let installer: ClaudeSkillInstaller
    @State private var status: ClaudeSkillInstaller.Status?
    @State private var failure: String?

    var body: some View {
        Section {
            LabeledContent("Command") {
                Text(verbatim: installer.command.path).font(.caption.monospaced()).textSelection(.enabled)
                    .lineLimit(1).truncationMode(.middle)
            }
            LabeledContent("Claude Code skill") {
                HStack(spacing: 8) {
                    if let status {
                        Text(statusText(status)).foregroundStyle(.secondary)
                        Button(installTitle(status)) { change { try $0.install() } }
                        if status != .notInstalled {
                            Button("Remove") { change { try $0.uninstall() } }
                        }
                    }
                }
            }
            if let failure { Text(failure).foregroundStyle(.secondary) }
        } header: {
            Text("Use from Claude Code")
        } footer: {
            Text(
                """
                With the skill, Claude Code in each repository can show a file in Runa: "Show me this in Runa". \
                Runa writes the skill to ~/.claude/skills/runa-show. The command only shows a folder or a file.
                """)
        }
        .task { status = await Task.detached { [installer] in installer.status }.value }
    }

    private func installTitle(_ status: ClaudeSkillInstaller.Status) -> LocalizedStringKey {
        switch status {
        case .notInstalled: "Install"
        case .installed: "Install Again"
        case .outdated: "Update"
        }
    }

    private func statusText(_ status: ClaudeSkillInstaller.Status) -> String {
        switch status {
        case .notInstalled: String(localized: "Not installed")
        case .installed: String(localized: "Installed")
        case .outdated: String(localized: "Out of date")
        }
    }

    private func change(_ action: @escaping @Sendable (ClaudeSkillInstaller) throws -> Void) {
        Task {
            let (new, message) = await Task.detached { [installer] in
                do {
                    try action(installer)
                    return (installer.status, String?.none)
                } catch {
                    return (installer.status, error.localizedDescription)
                }
            }.value
            status = new
            failure = message
        }
    }
}
