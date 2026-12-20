import AppKit
import SwiftTerm
import SwiftUI
import Testing

@testable import FeatureTerminal

/// Starts a real shell (`/bin/sh`, no user configuration) in a tab and reads its output.
@MainActor
struct TerminalShellTests {
    @Test func aTabRunsAShellInItsFolder() async throws {
        let name = "runa-terminal-tests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("/bin/sh", forKey: TerminalPreferences.shellKey)
        let model = TerminalModel(defaultDirectory: URL(fileURLWithPath: "/usr/share"), defaults: defaults)
        let id = model.openTab(command: "echo in:$(pwd)")
        defer { model.closeTab(id) }
        let store = try #require(model.host as? TerminalViewStore)
        let view = store.view(for: model.sessions[0], in: model)
        var text = ""
        for _ in 0..<200 where !text.contains("in:/usr/share") {
            try await Task.sleep(for: .milliseconds(50))
            view.selectAll()
            text = view.getSelection() ?? ""
        }
        #expect(text.contains("in:/usr/share"))
    }
}
