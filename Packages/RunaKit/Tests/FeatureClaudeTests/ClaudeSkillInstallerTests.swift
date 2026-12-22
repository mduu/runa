import Foundation
import Testing

@testable import FeatureClaude

struct ClaudeSkillInstallerTests {
    private let skills = FileManager.default.temporaryDirectory.appending(path: "Skills-\(UUID().uuidString)")
    private let suite = "skill-update-\(UUID().uuidString)"

    private func installer(_ command: String = "/Applications/Runa.app/Contents/Resources/runa")
        -> ClaudeSkillInstaller
    {
        ClaudeSkillInstaller(
            command: URL(fileURLWithPath: command), skillsDirectory: skills,
            remove: { try FileManager.default.removeItem(at: $0) })
    }

    private func update(_ installer: ClaudeSkillInstaller) throws -> ClaudeSkillUpdate {
        ClaudeSkillUpdate(installer: installer, defaults: try #require(UserDefaults(suiteName: suite)))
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
        #expect(skill.contains("'/Applications/Runa.app/Contents/Resources/runa' <argument>…"))
        #expect(skill.contains("| `<file>:<line>` |"))
        #expect(skill.contains("| `<file>#<anchor>` |"))
        #expect(skill.hasSuffix("```\n"))
    }

    @Test func aPathWithShellCharactersStaysOneWord() {
        let skill = ClaudeSkillInstaller.skill(command: "/Users/it's \"$HOME\" `x`/Runa.app/Contents/Resources/runa")
        #expect(skill.contains("runa='/Users/it'\\''s \"$HOME\" `x`/Runa.app/Contents/Resources/runa'\n"))
    }

    @Test func asksOneTimeForASkillThatIsOutOfDate() async throws {
        defer { cleanUp() }
        try installer("/Old/Runa.app/Contents/Resources/runa").install()
        let current = installer()
        #expect(try await update(current).shouldAsk())
        // The user said "Later": the next start does not ask again for the same skill.
        #expect(try await !update(current).shouldAsk())
        #expect(current.status == .outdated)
        // A different skill (a later version, or the app moved): Runa asks again.
        #expect(try await update(installer("/Users/me/Apps/Runa.app/Contents/Resources/runa")).shouldAsk())
    }

    @Test func twoCopiesOfRunaDoNotAskInTurns() async throws {
        defer { cleanUp() }
        try installer("/Old/Runa.app/Contents/Resources/runa").install()
        let build = installer("/Users/me/Build/Runa.app/Contents/Resources/runa")
        #expect(try await update(installer()).shouldAsk())
        #expect(try await update(build).shouldAsk())
        #expect(try await !update(installer()).shouldAsk())
        #expect(try await !update(build).shouldAsk())
    }

    @Test func theAnswerOfRuna03StillCounts() async throws {
        defer { cleanUp() }
        try installer("/Old/Runa.app/Contents/Resources/runa").install()
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(installer().fingerprint, forKey: ClaudeSkillUpdate.askedKey)
        #expect(try await !update(installer()).shouldAsk())
    }

    @Test func anUpdateKeepsADifferentSkillForTheUser() throws {
        defer { cleanUp() }
        let kept = skills.appending(path: "kept.md")
        let installer = ClaudeSkillInstaller(
            command: URL(fileURLWithPath: "/Applications/Runa.app/Contents/Resources/runa"), skillsDirectory: skills,
            remove: { [kept] in try FileManager.default.moveItem(at: $0, to: kept) })
        try installer.install()
        #expect(!FileManager.default.fileExists(atPath: kept.path))
        try Data("my own skill".utf8).write(to: installer.skillFile)
        try installer.install()
        #expect(installer.status == .installed)
        #expect(try String(contentsOf: kept, encoding: .utf8) == "my own skill")
        // The same skill again: nothing to keep.
        try FileManager.default.removeItem(at: kept)
        try installer.install()
        #expect(!FileManager.default.fileExists(atPath: kept.path))
    }

    @Test func doesNotAskWithoutASkillOrWithTheCurrentOne() async throws {
        defer { cleanUp() }
        let current = installer()
        #expect(try await !update(current).shouldAsk())
        try current.install()
        #expect(try await !update(current).shouldAsk())
    }
}
