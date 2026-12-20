import Foundation
import Observation
import Platform
import RunaCore

/// The open document: load, edit, save and changes on disk (specs/architecture.md §6).
///
/// The rule behind every path here: no text is lost, neither the user's nor the one on disk.
@MainActor
@Observable
public final class DocumentModel {
    public enum Mode: String, Sendable { case live, source }

    public enum Banner: Equatable, Sendable {
        /// The file changed on disk while the buffer has unsaved edits.
        case changedOnDisk
        case deletedOnDisk
        case notUTF8
        /// The user took the version on disk. Their own text is still here (`keptTexts`).
        case tookTheirs
        case saveFailed(String)
    }

    /// Asks the editor to show a range.
    public struct ScrollRequest: Equatable, Sendable {
        let id = UUID()
        let range: NSRange
    }

    public private(set) var document: DocumentID?
    public private(set) var text = ""
    private var problem: Banner?
    /// The user's text after *Take Theirs*, until *Dismiss*.
    private var keptTexts: [DocumentID: String] = [:]
    /// The frontmatter that the live preview shows above the text. It is fixed while the user types, so that the
    /// editor and the model always split the text at the same place.
    private(set) var frontmatterBlock = ""
    public private(set) var isDirty = false
    public private(set) var isLoading = false
    public var mode: Mode {
        didSet { frontmatterBlock = Frontmatter(text).block }
    }
    public var isLocked = false
    public var isFindPresented = false
    public internal(set) var scrollRequest: ScrollRequest?

    /// The text on disk, for *Show Changes*.
    public private(set) var textOnDisk = ""

    @ObservationIgnored private var file: TextFile?
    /// The bytes on disk as Runa last saw them. Saving over anything else needs the user's choice.
    @ObservationIgnored private var base: Data?
    @ObservationIgnored private var parked: [DocumentID: Parked] = [:]
    @ObservationIgnored private var autosave: Task<Void, Never>?
    @ObservationIgnored private var lastWork: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var replaced: Replaced?
    @ObservationIgnored var scrollOffsets: [String: CGFloat] = [:]
    @ObservationIgnored let link = EditorLink()
    @ObservationIgnored private let disk: DocumentDisk
    @ObservationIgnored private let autosaveDelay: Duration

    /// Unsaved text that waits for a decision while another document is open.
    private struct Parked {
        let text: String
        let file: TextFile
        let base: Data?
        let banner: Banner
    }

    /// What the editor showed before a reload. The engine reports a key press one turn later, so the first edit after
    /// a reload can still belong to the old text.
    private struct Replaced {
        let text: String
        let block: String
        let base: Data?
        let time: ContinuousClock.Instant
    }

    public init(
        mode: Mode = .live, fileSystem: any FileSystem = LocalFileSystem(), autosaveDelay: Duration = .seconds(1)
    ) {
        self.mode = mode
        disk = DocumentDisk(fileSystem: fileSystem)
        self.autosaveDelay = autosaveDelay
    }

    /// The message above the document.
    public var banner: Banner? {
        problem ?? (document.flatMap { keptTexts[$0] } == nil ? nil : .tookTheirs)
    }

    public var isReadOnly: Bool { isLocked || file == nil || banner == .notUTF8 }

    /// Documents with text that is not on disk. Quitting must ask first.
    public var unsavedDocuments: [DocumentID] {
        (isDirty ? [document].compactMap(\.self) : []) + parked.keys
    }

    // MARK: Open and close

    public func open(_ id: DocumentID, locked: Bool = false) async {
        guard id != document else { return }
        generation += 1
        let request = generation
        await flush()
        guard request == generation else { return }
        isLoading = true
        let data = await read(id)
        // Typing can arrive while the new file loads.
        await flush()
        guard request == generation else { return }
        isLoading = false
        park()
        reset()
        document = id
        isLocked = locked
        if let waiting = parked.removeValue(forKey: id) {
            text = waiting.text
            file = waiting.file
            base = waiting.base
            problem = waiting.banner
            frontmatterBlock = Frontmatter(text).block
            isDirty = true
            await checkDisk()
            return
        }
        show(data)
    }

    public func close() async {
        generation += 1
        await flush()
        park()
        reset()
    }

    /// Drops the open document with its text (the user chose *Close* for a deleted file).
    public func discard() {
        generation += 1
        reset()
    }

    /// A file was renamed in Runa: the buffer stays, only the name changes.
    public func renamed(_ old: DocumentID, to new: DocumentID) {
        if document == old { document = new }
        if let waiting = parked.removeValue(forKey: old) { parked[new] = waiting }
        if let kept = keptTexts.removeValue(forKey: old) { keptTexts[new] = kept }
    }

    private func reset() {
        autosave?.cancel()
        document = nil
        text = ""
        frontmatterBlock = ""
        replaced = nil
        file = nil
        base = nil
        problem = nil
        isDirty = false
        isFindPresented = false
        scrollRequest = nil
    }

    private func park() {
        guard isDirty, let document, let file else { return }
        parked[document] = Parked(text: text, file: file, base: base, banner: problem ?? .changedOnDisk)
    }

    private func show(_ data: Data?) {
        guard let data else {
            problem = .deletedOnDisk
            return
        }
        base = data
        if let decoded = TextFile(data) {
            file = decoded
            text = decoded.text
            problem = nil
        } else {
            file = nil
            text = String(decoding: data, as: UTF8.self)
            problem = .notUTF8
        }
        frontmatterBlock = Frontmatter(text).block
        isDirty = false
    }

    // MARK: Edit and save

    /// The live preview reports the text below the frontmatter.
    func editBody(_ body: String, of id: DocumentID) {
        guard id == document, file != nil, !isLocked else { return }
        let new = frontmatterBlock + body
        if let replaced, replaced.time.duration(to: .now) < .seconds(2) {
            let old = replaced.block + body
            if TextChange.size(from: replaced.text, to: old) < TextChange.size(from: text, to: new) {
                // Typed into the text from before the reload: both versions stay.
                textOnDisk = text
                base = replaced.base
                frontmatterBlock = replaced.block
                text = old
                isDirty = true
                problem = .changedOnDisk
                self.replaced = nil
                return
            }
        }
        edit(new, of: id)
    }

    /// The editor reports the whole text after a change by the user.
    public func edit(_ newText: String, of id: DocumentID) {
        guard id == document, file != nil, !isLocked, newText != text else { return }
        text = newText
        isDirty = true
        replaced = nil
        scheduleAutosave()
    }

    private var canSave: Bool {
        switch problem {
        case .changedOnDisk, .deletedOnDisk, .notUTF8: false
        case nil, .tookTheirs, .saveFailed: true
        }
    }

    private func scheduleAutosave() {
        autosave?.cancel()
        guard canSave else { return }
        autosave = Task { [autosaveDelay] in
            try? await Task.sleep(for: autosaveDelay)
            guard !Task.isCancelled else { return }
            await save()
        }
    }

    /// Saves until nothing is left to save, or until something needs the user.
    public func flush() async {
        // Text views report their last change with the next turn of the main queue.
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        while isDirty, canSave {
            await save()
            if case .saveFailed = problem { return }
        }
    }

    public func save() async {
        await serialized { await self.writeBuffer() }
    }

    /// Loads, saves and checks run one after the other.
    private func serialized(_ work: @escaping @MainActor () async -> Void) async {
        let previous = lastWork
        let task = Task {
            await previous?.value
            await work()
        }
        lastWork = task
        await task.value
    }

    private func writeBuffer() async {
        guard isDirty, canSave, let document, let file else { return }
        let saved = text
        let data = file.data(for: saved)
        let result = await disk.save(data, to: document.url, replacing: base)
        guard document == self.document else { return }
        switch result {
        case .saved:
            self.base = data
            isDirty = text != saved
            if case .saveFailed = problem { problem = nil }
            if isDirty { scheduleAutosave() }
        case .changed(let current):
            textOnDisk = TextFile(current)?.text ?? String(decoding: current, as: UTF8.self)
            problem = .changedOnDisk
        case .deleted: problem = .deletedOnDisk
        case .failed(let message): problem = .saveFailed(message)
        }
    }

}

// MARK: Changes on disk

extension DocumentModel {
    private func read(_ id: DocumentID) async -> Data? {
        await disk.read(id.url)
    }

    /// Compares the buffer with the disk after a file event.
    public func checkDisk() async {
        await serialized { await self.compareWithDisk() }
    }

    private func compareWithDisk() async {
        guard let document else { return }
        let current = await read(document)
        guard document == self.document else { return }
        guard let current else {
            problem = .deletedOnDisk
            return
        }
        guard current != base else {
            if problem == .deletedOnDisk {
                problem = nil
                scheduleAutosave()
            }
            return
        }
        guard isDirty else {
            let previous = Replaced(text: text, block: frontmatterBlock, base: base, time: .now)
            show(current)
            replaced = previous
            return
        }
        if let file, file.data(for: text) == current {
            // Someone wrote the same text.
            base = current
            isDirty = false
            problem = nil
            return
        }
        textOnDisk = TextFile(current)?.text ?? String(decoding: current, as: UTF8.self)
        problem = .changedOnDisk
    }

    /// Writes the user's text over the version on disk.
    public func keepMine() async {
        guard problem == .changedOnDisk, let document else { return }
        // Take what is on disk now as seen, so only this version is replaced.
        let current = await read(document)
        guard document == self.document else { return }
        base = current
        problem = nil
        await save()
    }

    /// Loads the version on disk. The user's text stays reachable.
    public func takeTheirs() async {
        guard problem == .changedOnDisk, let document else { return }
        let current = await read(document)
        guard document == self.document, let current else { return }
        let mine = text
        keptTexts[document] = mine
        show(current)
    }

    /// Puts the user's text back. The other text takes its place, so this works in both directions.
    public func restoreMine() {
        guard problem == nil, let document, let mine = keptTexts[document], file != nil, !isLocked else { return }
        keptTexts[document] = text
        frontmatterBlock = Frontmatter(mine).block
        edit(mine, of: document)
    }

    public func dismissBanner() {
        if let document { keptTexts[document] = nil }
    }

    /// Writes a deleted file again.
    public func saveAgain() async {
        guard problem == .deletedOnDisk, let document, let file else { return }
        let message = await disk.restore(file.data(for: text), to: document.url)
        guard document == self.document else { return }
        if let message {
            problem = .saveFailed(message)
        } else {
            problem = nil
            await checkDisk()
        }
    }
}

extension DocumentModel {
    // MARK: Navigation in the document

    public func scroll(to range: NSRange) {
        scrollRequest = ScrollRequest(range: range)
    }

    /// Jumps to a heading by its anchor.
    public func scroll(toAnchor anchor: String) {
        let wanted = anchor.lowercased()
        if let item = Outline.items(in: text).first(where: { $0.anchor == wanted }) { scroll(to: item.range) }
    }

    /// Jumps to a line (from 0).
    public func scroll(toLine line: Int) {
        let source = text as NSString
        var location = 0
        for _ in 0..<line where location < source.length {
            location = NSMaxRange(source.lineRange(for: NSRange(location: location, length: 0)))
        }
        guard location < source.length else { return }
        scroll(to: source.lineRange(for: NSRange(location: location, length: 0)))
    }
}
