import Foundation
import Testing

@testable import FeatureClaude

struct ClaudeSkillInstallerTests {
    private let skills = FileManager.default.temporaryDirectory.appending(path: "Skills-\(UUID().uuidString)")
    private let suite = "skill-update-\(UUID().uuidString)"

    private func installer(_ command: String = "/Applications/Runa.app/Contents/Resources/runa")
        -> ClaudeSkillInstaller
    {
        ClaudeSkillInstaller(command: URL(fileURLWithPath: command), skillsDirectory: skills)
    }

    private func update(_ installer: ClaudeSkillInstaller) -> ClaudeSkillUpdate {
        ClaudeSkillUpdate(installer: installer, defaults: UserDefaults(suiteName: suite) ?? .standard)
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(at: skills)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    @Test func installsUpdatesAndRemoves() throws {
        defer { cleanUp() }
        let installer = installer()
        #expect(installer.status == .notInstalled)
        try installer.install()
        #expect(installer.status == .installed)
        #expect(installer.skillFile.path.hasSuffix("runa-show/SKILL.md"))
        // A Runa at a different path: the skill names the old one until the user updates it.
        let moved = self.installer("/Users/me/Apps/Runa.app/Contents/Resources/runa")
        #expect(moved.status == .outdated)
        try moved.install()
        #expect(moved.status == .installed)
        try moved.uninstall()
        #expect(moved.status == .notInstalled)
        try moved.uninstall()
    }

    @Test func theSkillNamesTheCommandOfThisRunaAndItsArguments() {
        let skill = ClaudeSkillInstaller.skill(command: "/Applications/Runa.app/Contents/Resources/runa")
        #expect(skill.hasPrefix("---\nname: runa-show\ndescription: "))
        #expect(skill.contains("\"/Applications/Runa.app/Contents/Resources/runa\" <argument>…"))
        #expect(skill.contains("| `<file>:<line>` |"))
        #expect(skill.contains("| `<file>#<anchor>` |"))
        #expect(skill.hasSuffix("```\n"))
    }

    @Test func asksOneTimeForASkillThatIsOutOfDate() async throws {
        defer { cleanUp() }
        try installer("/Old/Runa.app/Contents/Resources/runa").install()
        let current = installer()
        #expect(await update(current).shouldAsk())
        // The user said "Later": the next start does not ask again for the same skill.
        #expect(await !update(current).shouldAsk())
        #expect(current.status == .outdated)
        // A different skill (a later version, or the app moved): Runa asks again.
        #expect(await update(installer("/Users/me/Apps/Runa.app/Contents/Resources/runa")).shouldAsk())
    }

    @Test func doesNotAskWithoutASkillOrWithTheCurrentOne() async throws {
        defer { cleanUp() }
        let current = installer()
        #expect(await !update(current).shouldAsk())
        try current.install()
        #expect(await !update(current).shouldAsk())
    }
}
