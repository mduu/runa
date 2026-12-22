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
                This version of Runa has a newer skill for Claude Code (runa-show). \
                You can also update it later: Settings → Claude → Use from Claude Code.
                """)
        question.addButton(withTitle: String(localized: "Update"))
        question.addButton(withTitle: String(localized: "Later"))
        guard question.runModal() == .alertFirstButtonReturn else { return }
        do {
            try installer.install()
        } catch {
            let failure = NSAlert()
            failure.messageText = String(localized: "Runa could not update the skill")
            failure.informativeText = error.localizedDescription
            failure.runModal()
        }
    }
}
