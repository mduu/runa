import Foundation
import Testing

@testable import FeatureTerminal

@MainActor
private final class FakeHost: TerminalProcessHosting {
    var terminated: [TerminalSession.ID] = []
    func terminate(_ id: TerminalSession.ID) { terminated.append(id) }
}

@MainActor
struct TerminalModelTests {
    private let host = FakeHost()
    private let folder = URL(fileURLWithPath: "/repo")

    @Test func tabsOpenInTheGivenFolderAndEndTheirProcess() {
        let model = TerminalModel(defaultDirectory: folder, host: host)
        model.show()
        let first = model.sessions[0].id
        let second = model.openTab(directory: URL(fileURLWithPath: "/other"))
        #expect(model.sessions.map(\.directory.path) == ["/repo", "/other"])
        model.closeTab(second)
        #expect(model.selectedID == first)
        model.closeTab(first)
        #expect(!model.isPresented)
        #expect(host.terminated == [second, first])
    }

    @Test func aDocumentPathCannotRunACommand() throws {
        let model = TerminalModel(defaultDirectory: folder, host: host)
        model.openClaude(in: folder, document: "it's $(rm -rf x).md")
        let command = try #require(model.sessions.first?.command)
        #expect(command.hasSuffix(#" '@it'\''s $(rm -rf x).md '"#))
    }
}

struct ShellLaunchTests {
    @Test func startsALoginShellWithoutCallerVariables() {
        let launch = ShellLaunch.make(
            shell: "/bin/zsh", command: nil, baseEnvironment: ["CLAUDECODE": "1", "HOME": "/h"])
        #expect(launch.execName == "-zsh")
        #expect(launch.environment.contains("HOME=/h"))
        #expect(!launch.environment.contains { $0.hasPrefix("CLAUDECODE") })
    }
}
