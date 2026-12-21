import AppKit
import Foundation
import Observation
import Platform

/// Owns the terminal processes of the sessions (PTY views in the app, fakes in tests).
@MainActor
public protocol TerminalProcessHosting: AnyObject {
    /// Ends the session's process and releases its view.
    func terminate(_ id: TerminalSession.ID)
}

/// Opens a folder in an external terminal app.
@MainActor
public protocol ExternalTerminalOpening {
    func open(_ directory: URL, bundleIdentifier: String) async throws
}

/// Tabs of the terminal panel. Sessions live here, so they survive switching documents
/// and hiding the panel. The app decides where new tabs start (`defaultDirectory`).
@MainActor
@Observable
public final class TerminalModel {
    public var isPresented = false {
        didSet { clearAttention() }
    }
    public private(set) var sessions: [TerminalSession] = [] {
        didSet { saveClaudeSessions() }
    }
    public var selectedID: TerminalSession.ID? {
        didSet { clearAttention() }
    }
    /// A tab that is not in view rang the bell.
    @ObservationIgnored public var onAttention: ((TerminalSession, _ appIsActive: Bool) -> Void)?
    /// Working directory of new tabs without an explicit directory (the current worktree or home).
    public var defaultDirectory: URL
    /// Title of new tabs without an explicit title.
    public var defaultTitle: String
    /// Error shown to the user (e.g. the external terminal app is missing).
    public var errorMessage: String?

    /// Opens a file that the user ⌘-clicked in the terminal.
    @ObservationIgnored public var openFile: (TerminalLink) -> Void = { _ in }

    @ObservationIgnored let host: any TerminalProcessHosting
    @ObservationIgnored private let opener: any ExternalTerminalOpening
    @ObservationIgnored private let defaults: UserDefaults
    /// `nil`: this panel forgets its tabs.
    @ObservationIgnored private let claudeSessions: JSONStore<[SavedClaudeSession]>?
    /// What the file holds, so that a change of a title or a bell does not touch the disk.
    @ObservationIgnored private var savedClaudeSessions: [SavedClaudeSession] = []
    /// The last write. Each write waits for the one before, so the file gets the newest list.
    @ObservationIgnored private var saving: Task<Void, Never>?

    /// - Parameter memory: the folder in which Runa remembers the tabs with Claude Code. Only one panel may use it.
    public init(
        defaultDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        host: (any TerminalProcessHosting)? = nil,
        opener: any ExternalTerminalOpening = ExternalTerminalLauncher(),
        defaults: UserDefaults = .standard, memory: URL? = nil
    ) {
        self.defaultDirectory = defaultDirectory
        defaultTitle = (defaultDirectory.path as NSString).abbreviatingWithTildeInPath
        self.host = host ?? TerminalViewStore()
        self.opener = opener
        self.defaults = defaults
        claudeSessions = memory.map { JSONStore(name: "terminal-sessions.json", directory: $0) }
        savedClaudeSessions = claudeSessions?.load() ?? []
        sessions = savedClaudeSessions.map { saved in
            var session = TerminalSession(title: saved.title, directory: saved.directory, isClaude: true)
            session.isRestored = true
            session.hasExited = true
            return session
        }
        selectedID = sessions.first?.id
    }

    public var selectedSession: TerminalSession? {
        sessions.first { $0.id == selectedID }
    }

    // MARK: Settings

    /// Configured shell, or the user's login shell.
    public var shell: String {
        let configured = defaults.string(forKey: TerminalPreferences.shellKey) ?? ""
        return configured.isEmpty ? ShellLaunch.loginShell() : configured
    }

    public var externalTerminal: ExternalTerminal {
        get {
            access(keyPath: \.externalTerminal)
            let configured = defaults.string(forKey: TerminalPreferences.externalTerminalKey) ?? ""
            return configured.isEmpty ? .terminal : .named(configured)
        }
        set {
            withMutation(keyPath: \.externalTerminal) {
                defaults.set(newValue.bundleIdentifier, forKey: TerminalPreferences.externalTerminalKey)
            }
        }
    }

    /// The known terminal apps that are installed, plus the configured one (to choose from in the panel).
    public var installedExternalTerminals: [ExternalTerminal] {
        let installed = ExternalTerminal.presets.filter { isInstalled($0.bundleIdentifier) }
        return installed.contains(externalTerminal) ? installed : installed + [externalTerminal]
    }

    @ObservationIgnored var isInstalled: (String) -> Bool = { bundleIdentifier in
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) != nil
    }

    // MARK: Tabs

    /// Opens and selects a new tab (and shows the panel). `command` runs first, then an interactive shell.
    @discardableResult
    public func openTab(
        title: String? = nil, directory: URL? = nil, command: String? = nil, isClaude: Bool = false
    ) -> TerminalSession.ID {
        let session = TerminalSession(
            title: title ?? defaultTitle, directory: directory ?? defaultDirectory, command: command,
            isClaude: isClaude)
        sessions.append(session)
        selectedID = session.id
        isPresented = true
        return session.id
    }

    /// Closes a tab and ends its process; selects the neighbour and hides the panel after the last tab.
    public func closeTab(_ id: TerminalSession.ID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions.remove(at: index)
        host.terminate(id)
        if selectedID == id {
            selectedID = sessions.indices.contains(index) ? sessions[index].id : sessions.last?.id
        }
        if sessions.isEmpty { isPresented = false }
    }

    /// Shows or hides the panel; showing an empty panel opens a first tab.
    public func toggle() {
        if isPresented {
            isPresented = false
        } else {
            show()
        }
    }

    /// Shows the panel with at least one tab.
    public func show() {
        isPresented = true
        if sessions.isEmpty { openTab() }
        if selectedSession == nil { selectedID = sessions.first?.id }
    }

    /// Shows one tab.
    public func reveal(_ id: TerminalSession.ID) {
        guard sessions.contains(where: { $0.id == id }) else { return }
        selectedID = id
        isPresented = true
    }

    func updateTitle(_ title: String, of id: TerminalSession.ID) {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].title = trimmed
        if Self.isClaudeTitle(trimmed) { sessions[index].isClaude = true }
    }

    /// Claude Code names its tab "Claude Code", after a symbol for its state. So Runa also remembers a `claude` that
    /// the user started by hand. A path or a file such as `CLAUDE.md` in the title of a shell does not count.
    static func isClaudeTitle(_ title: String) -> Bool {
        title.drop { !$0.isLetter }.lowercased().hasPrefix("claude code")
    }

    /// The bell of a session: a dot on its tab unless the user looks at it, and the app knows.
    func ringBell(_ id: TerminalSession.ID, appIsActive: Bool) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        let inView = isPresented && selectedID == id && appIsActive
        guard !inView else { return }
        sessions[index].needsAttention = true
        onAttention?(sessions[index], appIsActive)
    }

    /// The tab in view needs no dot. The app calls it when it comes to the front again.
    public func clearAttention() {
        guard isPresented, let index = sessions.firstIndex(where: { $0.id == selectedID }),
            sessions[index].needsAttention
        else { return }
        sessions[index].needsAttention = false
    }

    func markExited(_ id: TerminalSession.ID, code: Int32?) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].hasExited = true
        sessions[index].exitCode = code
    }

    // MARK: Claude Code

    /// Runs the user's `claude` in a new tab. The path of a document is quoted for the shell.
    public func openClaude(in directory: URL, document: String? = nil) {
        let prompt = document.map { " " + Self.quoted("@" + $0 + " ") } ?? ""
        openTab(
            title: Self.claudeTitle(directory), directory: directory,
            command: Self.claude + prompt, isClaude: true)
    }

    /// Continues the last conversation in the folder of a tab from before the last start, in the place of the tab.
    public func resume(_ id: TerminalSession.ID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }), sessions[index].isRestored else { return }
        let old = sessions[index]
        guard FileManager.default.fileExists(atPath: old.directory.path) else {
            errorMessage = String(localized: "The folder of this session is gone: \(old.directory.path)")
            return
        }
        // `--continue` knows only the last conversation of a folder. With more Claude tabs there, the user picks.
        let shared = sessions.contains { $0.id != id && $0.isClaude && Self.same($0.directory, old.directory) }
        let session = TerminalSession(
            title: old.title, directory: old.directory,
            command: Self.claude + (shared ? " --resume" : " --continue"), isClaude: true)
        sessions[index] = session
        reveal(session.id)
    }

    private static var claude: String { quoted(ExecutableLocator.locate("claude")?.path ?? "claude") }

    /// Runa stores its own title, never the title that a program in the terminal sets.
    private func saveClaudeSessions() {
        guard let claudeSessions else { return }
        let saved = sessions.filter(\.isClaude).map {
            SavedClaudeSession(title: Self.claudeTitle($0.directory), directory: $0.directory)
        }
        guard saved != savedClaudeSessions else { return }
        savedClaudeSessions = saved
        saving = Task.detached { [previous = saving] in
            await previous?.value
            do {
                try claudeSessions.save(saved)
            } catch {
                RunaLog.logger("terminal").error("Saving failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// The tabs in a folder or below it. `running`: only tabs with a process, not the ones from before the last start.
    public func sessions(in root: URL, running: Bool = false) -> [TerminalSession.ID] {
        let root = root.standardizedFileURL.path
        return sessions.filter { session in
            let path = session.directory.standardizedFileURL.path
            return (path == root || path.hasPrefix(root + "/")) && !(running && session.isRestored)
        }
        .map(\.id)
    }

    /// Closes the tabs from before the last start whose folder is gone, for example after a worktree was removed.
    /// A folder on a disk that is not connected stays: its parent is gone too.
    public func forgetGoneFolders() {
        let manager = FileManager.default
        for session in sessions where session.isRestored {
            let parent = session.directory.deletingLastPathComponent().path
            if !manager.fileExists(atPath: session.directory.path), manager.fileExists(atPath: parent) {
                closeTab(session.id)
            }
        }
    }

    private static func same(_ first: URL, _ second: URL) -> Bool {
        first.standardizedFileURL.path == second.standardizedFileURL.path
    }

    /// Waits until the file holds the current tabs.
    func finishSaving() async { await saving?.value }

    private static func claudeTitle(_ directory: URL) -> String { "Claude · " + directory.lastPathComponent }

    /// `'…'` for the shell. A `'` inside becomes `'\\''`.
    static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: External terminal

    /// Opens the selected tab's directory (or the default directory) in the configured external terminal.
    public func openInExternalTerminal() async {
        let app = externalTerminal
        do {
            try await opener.open(
                selectedSession?.directory ?? defaultDirectory, bundleIdentifier: app.bundleIdentifier)
        } catch {
            errorMessage = String(localized: "Could not open \(app.name): \(error.localizedDescription)")
        }
    }
}
