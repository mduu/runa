import AppKit
import FeatureEditor
import FeatureTerminal
import Foundation
import Platform
import RunaCore

/// Files and folders that arrive from Finder, the command line, a link or a drop.
extension AppModel {
    /// Opens the app's windows. SwiftUI gives these actions to the app.
    struct Windows {
        var main: () -> Void = {}
        var file: (URL) -> Void = { _ in }
        var settings: () -> Void = {}
        var about: () -> Void = {}
    }

    /// Every document that is open in a window.
    var openDocuments: [DocumentModel] { [document] + files.values.map(\.document) }

    /// What the next command is for, while no window of a file is in front.
    var frontWindow: any DocumentWindow { files.values.first { $0.isOpen } ?? self }

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = DefaultApp.types
        panel.allowsMultipleSelection = true
        panel.showsHiddenFiles = true
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task { for url in urls { await open(url) } }
    }

    /// A folder goes to the library. A file in one of the user's folders opens in the main window, any other file in
    /// a window of its own.
    func open(_ url: URL, heading: String? = nil) async {
        let url = url.canonical
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return }
        if isDirectory.boolValue {
            windows.main()
            await startLibrary()
            await library.add(url)
            return
        }
        guard MarkdownFile.isMarkdown(url.path) else { return }
        guard await isInLibrary(url) else {
            await openAlone(url, heading: heading)
            return
        }
        // The main window must not open the last document while this one loads.
        arriving += 1
        defer { arriving -= 1 }
        windows.main()
        await startLibrary()
        guard let id = library.document(at: url) else { return }
        await show(id)
        if let heading { document.scroll(toAnchor: heading) }
    }

    /// A ⌘-click on a path in the terminal. Runa shows a file that is not Markdown in Finder, and never runs it.
    func openFromTerminal(_ link: TerminalLink) {
        guard MarkdownFile.isMarkdown(link.file.path) else {
            NSWorkspace.shared.activateFileViewerSelecting([link.file])
            return
        }
        Task { await open(OpenRequest(file: link.file, line: link.line)) }
    }

    /// What Finder, the `runa` command or a path in the terminal asks for.
    func open(_ request: OpenRequest) async {
        await open(request.file, heading: request.heading)
        let url = request.file.canonical
        guard let line = request.line, let shown = openDocuments.first(where: { $0.document?.url.canonical == url })
        else { return }
        shown.scroll(toLine: max(0, line - 1))
    }

    private func isInLibrary(_ url: URL) async -> Bool {
        if library.document(at: url) != nil { return true }
        // Worktrees lie outside their repository. Only a file below a `.git` needs the look at all of them.
        guard !library.folders.isEmpty, Self.isInRepository(url) else { return false }
        await startLibrary()
        return library.document(at: url) != nil
    }

    static func isInRepository(_ url: URL) -> Bool {
        var folder = url.deletingLastPathComponent()
        while folder.path != "/" {
            if FileManager.default.fileExists(atPath: folder.appending(path: ".git").path) { return true }
            folder.deleteLastPathComponent()
        }
        return false
    }

    private func openAlone(_ url: URL, heading: String?) async {
        let file = file(url)
        windows.file(url)
        NSDocumentController.shared.noteNewRecentDocumentURL(url)
        await file.load()
        if let heading { file.document.scroll(toAnchor: heading) }
    }

    func file(_ url: URL) -> FileWindowModel {
        if let file = files[url] { return file }
        let file = FileWindowModel(url: url, app: self)
        files[url] = file
        return file
    }

    /// The window of a file closed. If its text cannot be saved, the window comes back with the question.
    func closed(_ file: FileWindowModel) async {
        file.isOpen = false
        await file.document.flush()
        guard !file.isOpen else { return }
        if file.document.unsavedDocuments.isEmpty {
            file.end()
            if frontFile === file { frontFile = nil }
            files[file.url] = nil
        } else {
            windows.file(file.url)
        }
    }

    /// A window came to the front. Others than the main window and those of files (settings, diagrams) change nothing.
    func cameToFront(_ window: NSWindow) {
        if let file = files.values.first(where: { $0.window === window }) {
            frontFile = file
        } else if window.identifier?.rawValue.hasPrefix(RunaApp.mainWindow) == true {
            frontFile = nil
        }
    }

    // MARK: All documents

    func flushAll() async { for document in openDocuments { await document.flush() } }
    func checkAllDisks() async { for document in openDocuments { await document.checkDisk() } }
}
