import AppKit
import OSLog
import Platform
@preconcurrency import SwiftTerm

/// SwiftTerm's terminal view plus images and files: ⌘V with an image (a screenshot) and no text, or a drop of
/// files or an image, types the path — Claude Code then reads the image. Images without a file are written to
/// `TerminalPasteFiles.directory` first.
final class RunaTerminalView: LocalProcessTerminalView {
    private let logger = RunaLog.logger("terminal")
    /// The folder where the session started.
    var startFolder: URL?
    /// Gets a file that the user ⌘-clicked.
    var openFile: ((TerminalLink) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .png, .tiff])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// A file goes to Runa, never to the system: a click must not start anything. Web links open as usual.
    override func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        if let openFile, let link = TerminalLink.find(request.link, in: folders) {
            openFile(link)
        } else if let scheme = URL(string: request.link)?.scheme?.lowercased(), ["http", "https"].contains(scheme) {
            super.requestOpenLink(source: source, request: request)
        } else {
            NSSound.beep()
        }
    }

    private var pressedCell: (column: Int, row: Int)?

    override func mouseDown(with event: NSEvent) {
        pressedCell =
            event.modifierFlags.contains(.command) ? cell(at: convert(event.locationInWindow, from: nil)) : nil
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        let released = cell(at: convert(event.locationInWindow, from: nil))
        guard let pressed = pressedCell, let released, pressed == released, event.modifierFlags.contains(.command),
            let line = visibleRowsText(pressed.row..<(pressed.row + 1)).first,
            let name = TerminalLink.name(in: line, at: pressed.column),
            let link = TerminalLink.find(name, in: folders)
        else { return }
        openFile?(link)
    }

    /// The visible cell under a point, calculated as SwiftTerm does it. Row 0 is at the top.
    func cell(at point: NSPoint) -> (column: Int, row: Int)? {
        let rows = terminalStateSnapshot().dimensions.rows
        let size = NSSize(width: caretFrame.width, height: getOptimalFrameSize().height / CGFloat(max(1, rows)))
        guard size.width > 0, size.height > 0, bounds.contains(point) else { return nil }
        let row = Int((bounds.height - point.y) / size.height)
        return row < rows ? (Int(point.x / size.width), row) : nil
    }

    private var folders: [URL] { [shellFolder, startFolder].compactMap(\.self) }

    /// Where the shell is now.
    private var shellFolder: URL? {
        guard process.running else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(process.shellPid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        return path.isEmpty ? nil : URL(fileURLWithPath: path, isDirectory: true)
    }

    override func paste(_ sender: Any) {
        let pasteboard = NSPasteboard.general
        guard pasteboard.string(forType: .string) == nil, let path = imagePath(from: pasteboard) else {
            super.paste(sender)
            return
        }
        pasteText(TerminalPasteFiles.text(for: [path]))
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        paths(from: sender.draggingPasteboard).isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let paths = paths(from: sender.draggingPasteboard)
        guard !paths.isEmpty else { return false }
        window?.makeFirstResponder(self)
        pasteText(TerminalPasteFiles.text(for: paths))
        return true
    }

    /// Dropped files, else a dropped image written to a file.
    func paths(from pasteboard: NSPasteboard) -> [String] {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? []
        let files = urls.compactMap { ($0 as? URL)?.path }
        if !files.isEmpty { return files }
        return imagePath(from: pasteboard).map { [$0] } ?? []
    }

    private func imagePath(from pasteboard: NSPasteboard) -> String? {
        guard let png = Self.png(from: pasteboard) else { return nil }
        do {
            return try TerminalPasteFiles.save(png: png).path
        } catch {
            logger.error("Could not save a pasted image: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func png(from pasteboard: NSPasteboard) -> Data? {
        if let png = pasteboard.data(forType: .png) { return png }
        guard let tiff = pasteboard.data(forType: .tiff), let image = NSBitmapImageRep(data: tiff) else { return nil }
        return image.representation(using: .png, properties: [:])
    }
}
