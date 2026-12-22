import AppKit
import FeatureClaude
import Foundation
import Platform

/// The Claude Code skill `runa-show` that the user installs in the settings.
extension AppModel {
    /// Nil in a build without the `runa` command.
    static var skillInstaller: ClaudeSkillInstaller? {
        guard let command = Bundle.main.url(forResource: "runa", withExtension: nil) else { return nil }
        // Tests and screenshots must not write into the user's folder of Claude Code.
        if let test = AppSupport.testDirectory {
            return ClaudeSkillInstaller(command: command, skillsDirectory: test.appending(path: "claude-skills"))
        }
        return ClaudeSkillInstaller(command: command)
    }

    /// After the start: this Runa came with a different skill than the installed one. Runa asks one time.
    func offerSkillUpdate() async {
        guard let installer = Self.skillInstaller, await ClaudeSkillUpdate(installer: installer).shouldAsk()
        else { return }
        let question = NSAlert()
        question.messageText = String(localized: "Update the Claude Code skill?")
        question.informativeText = String(
            localized: """
                The installed skill (runa-show) is different from the skill of this copy of Runa. \
                An update replaces the installed skill. \
                You can also update it later: Settings → Claude → Use from Claude Code.
                """)
        question.addButton(withTitle: String(localized: "Update"))
        question.addButton(withTitle: String(localized: "Later"))
        guard await question.answer() == .alertFirstButtonReturn else { return }
        do {
            try await Task.detached { try installer.install() }.value
        } catch {
            let failure = NSAlert()
            failure.messageText = String(localized: "Runa could not update the skill")
            failure.informativeText = error.localizedDescription
            _ = await failure.answer()
        }
    }
}

extension NSAlert {
    /// Shows the alert and waits for the answer. `runModal()` in a job of the main actor stops each other job of
    /// the main actor until the answer: saving, the chat, the next file. Here the run loop starts the alert, so the
    /// main actor continues its work behind it.
    func answer() async -> NSApplication.ModalResponse {
        await withCheckedContinuation { continuation in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { continuation.resume(returning: self.runModal()) }
            }
        }
    }
}
