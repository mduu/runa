import FeatureClaude
import SwiftUI

/// The settings for the `runa` command and its Claude Code skill.
struct SkillSection: View {
    let installer: ClaudeSkillInstaller
    @State private var status = ClaudeSkillInstaller.Status.notInstalled
    @State private var failure: String?

    var body: some View {
        Section {
            LabeledContent("Command") {
                Text(verbatim: installer.command.path).font(.caption.monospaced()).textSelection(.enabled)
                    .lineLimit(1).truncationMode(.middle)
            }
            LabeledContent("Claude Code skill") {
                HStack(spacing: 8) {
                    Text(statusText).foregroundStyle(.secondary)
                    Button(installTitle) { change { try installer.install() } }
                    if status != .notInstalled {
                        Button("Remove") { change { try installer.uninstall() } }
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
        .onAppear { status = installer.status }
    }

    private var installTitle: LocalizedStringKey {
        switch status {
        case .notInstalled: "Install"
        case .installed: "Install Again"
        case .outdated: "Update"
        }
    }

    private var statusText: String {
        switch status {
        case .notInstalled: String(localized: "Not installed")
        case .installed: String(localized: "Installed")
        case .outdated: String(localized: "Out of date")
        }
    }

    private func change(_ action: () throws -> Void) {
        do {
            try action()
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
        status = installer.status
    }
}
