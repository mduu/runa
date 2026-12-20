import AppKit
import DesignSystem
import Foundation
import OSLog
import Platform
@preconcurrency import SwiftTerm

/// Keeps one PTY terminal view per session alive, independent of the SwiftUI hierarchy,
/// so sessions survive switching tabs, pull requests and hiding the panel.
@MainActor
final class TerminalViewStore: TerminalProcessHosting {
    private var views: [TerminalSession.ID: LocalProcessTerminalView] = [:]
    private var delegates: [TerminalSession.ID: SessionDelegate] = [:]
    private let logger = RunaLog.logger("terminal")

    /// The session's terminal view; the shell is started on first access.
    func view(for session: TerminalSession, in model: TerminalModel) -> LocalProcessTerminalView {
        if let view = views[session.id] { return view }
        let view = RunaTerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 240))
        view.startFolder = session.directory
        view.openFile = { [weak model] in model?.openFile($0) }
        view.font = TerminalFonts.preferred(
            size: TerminalPreferences.fontSize(UserDefaults.standard.double(forKey: TerminalPreferences.fontSizeKey)))
        Self.configure(
            view, leftOptionIsMeta: UserDefaults.standard.bool(forKey: TerminalPreferences.leftOptionIsMetaKey))
        let delegate = SessionDelegate(id: session.id, model: model)
        view.processDelegate = delegate
        views[session.id] = view
        delegates[session.id] = delegate

        let launch = ShellLaunch.make(
            shell: model.shell, command: session.command, baseEnvironment: ProcessInfo.processInfo.environment)
        logger.info("Starting terminal session with \(launch.executable, privacy: .public)")
        view.startProcess(
            executable: launch.executable, args: launch.arguments, environment: launch.environment,
            execName: launch.execName, currentDirectory: session.directory.path)
        return view
    }

    /// Scrollback, keyboard and the ANSI colors (`TerminalPalette`) for every session. Option types what the layout
    /// puts on the key (`~ @ [ ] { } |` on Swiss and German keyboards) — on the left too unless the user made it
    /// Meta (`TerminalPreferences.leftOptionIsMetaKey`). With arrows, Backspace and Enter it is Meta on both sides
    /// (word jumps, ⌥⏎).
    static func configure(_ view: TerminalView, leftOptionIsMeta: Bool) {
        view.changeScrollback(ShellLaunch.scrollback)
        applyOption(leftOptionIsMeta: leftOptionIsMeta, to: view)
        view.installColors(
            TerminalPalette.ansi.map { color in
                let parts = TerminalPalette.components(color)
                return SwiftTerm.Color(red8: parts.red, green8: parts.green, blue8: parts.blue)
            })
    }

    static func applyOption(leftOptionIsMeta: Bool, to view: TerminalView) {
        view.optionAsMetaKey = leftOptionIsMeta
        view.optionAsMetaSide = .left
        view.optionAsMetaKeyForFunctionalKeys = true
    }

    func terminate(_ id: TerminalSession.ID) {
        guard let view = views.removeValue(forKey: id) else { return }
        delegates[id] = nil
        if view.process.running { view.terminate() }
        view.removeFromSuperview()
    }
}

/// Forwards SwiftTerm callbacks (title changes, process exit) to the model.
/// SwiftTerm delivers them on the main queue but its protocol is not actor-annotated, hence the hop.
@MainActor
private final class SessionDelegate: LocalProcessTerminalViewDelegate {
    private let id: TerminalSession.ID
    private weak var model: TerminalModel?

    init(id: TerminalSession.ID, model: TerminalModel) {
        self.id = id
        self.model = model
    }

    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        Task { @MainActor in self.model?.updateTitle(title, of: self.id) }
    }

    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    nonisolated func bellRang(source: LocalProcessTerminalView, style: BellStyle) {
        // SwiftTerm may report the bell from its parse thread: beep (what `playDefaultBell` does) on the main actor.
        let playsSound = style.playsSound
        Task { @MainActor in
            if playsSound { NSSound.beep() }
            self.model?.ringBell(self.id, appIsActive: NSApp.isActive)
        }
    }

    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) {
        Task { @MainActor in self.model?.markExited(self.id, code: exitCode) }
    }
}

@MainActor
enum TerminalFonts {
    /// Prefers an installed Nerd Font (prompt themes use its powerline glyphs), else the system monospaced font.
    static func preferred(size: CGFloat) -> NSFont {
        if let family = nerdFontFamily,
            let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
        {
            return font
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// Looked up once: scanning all font families on every size change is slow.
    private static let nerdFontFamily: String? = {
        let families = NSFontManager.shared.availableFontFamilies.filter { $0.contains("Nerd Font Mono") }
        let preferred = ["JetBrainsMono", "MesloLG", "Hack", "FiraCode", "SauceCodePro", "CaskaydiaCove"]
        return preferred.lazy.compactMap { name in families.first { $0.hasPrefix(name) } }.first ?? families.first
    }()
}
