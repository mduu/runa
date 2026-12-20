import AppKit
import DesignSystem
import MarkdownEngine
import RunaCore

/// The links in the drawing of an HTML block.
final class HTMLBlockLinks: Sendable {
    struct Link: Equatable, Sendable {
        let frame: NSRect
        let target: String
    }

    let links: [Link]

    init(_ links: [Link]) { self.links = links }

    /// The link under a point. The origin is at the top left.
    func target(at point: NSPoint) -> String? { links.first { $0.frame.contains(point) }?.target }

    // Swift cannot make a subclass of NSImage, so the links are attached to the image.
    private nonisolated(unsafe) static let key = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)

    static func of(_ image: NSImage) -> HTMLBlockLinks? {
        objc_getAssociatedObject(image, key) as? HTMLBlockLinks
    }

    func attach(to image: NSImage) { objc_setAssociatedObject(image, Self.key, self, .OBJC_ASSOCIATION_RETAIN) }
}

/// Draws raw HTML with the text system: no web view, no scripts, nothing from the web (specs/architecture.md §6.5).
struct HTMLRenderer: HTMLBlockRenderer {
    let document: DocumentID

    private final class Entry {
        let image: NSImage?
        /// Image files with their dates. A changed file needs a new drawing.
        let files: [URL: Date?]

        init(_ image: NSImage?, files: [URL: Date?]) { (self.image, self.files) = (image, files) }
    }

    private final class Cache: @unchecked Sendable {
        let entries = NSCache<NSString, Entry>()  // thread safe by its documentation

        init() { entries.countLimit = 256 }
    }
    private static let cache = Cache()

    static func date(of file: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    /// The engine styles text on the main thread only.
    func image(for html: String, width: CGFloat, font: NSFont, appearance: NSAppearance) -> NSImage? {
        nonisolated(unsafe) var result: NSImage?
        nonisolated(unsafe) let font = font
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        MainActor.assumeIsolated { result = image(for: html, width: width, font: font, isDark: isDark) }
        return result
    }

    @MainActor
    private func image(for html: String, width: CGFloat, font: NSFont, isDark: Bool) -> NSImage? {
        let key = "\(document.url.path)|\(width)|\(font.fontName)|\(font.pointSize)|\(isDark)|\(html)" as NSString
        if let entry = Self.cache.entries.object(forKey: key),
            entry.files.allSatisfy({ Self.date(of: $0.key) == $0.value })
        {
            return entry.image
        }
        // The last point is for the right border of a table.
        var builder = HTMLTextBuilder(document: document, width: width - 1, font: font, isDark: isDark)
        let image = HTMLFragment.parse(html).map { Self.draw(builder.text(of: $0), width: width) }
        Self.cache.entries.setObject(Entry(image, files: builder.files), forKey: key)
        return image
    }

    @MainActor
    private static func draw(_ text: NSAttributedString, width: CGFloat) -> NSImage {
        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: width - 1, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        // A tag without content, such as `</div>`, still needs a place for the caret.
        let size = NSSize(width: width, height: max(1, ceil(layout.usedRect(for: container).height)))

        var links: [HTMLBlockLinks.Link] = []
        let all = NSRange(location: 0, length: storage.length)
        storage.enumerateAttribute(.htmlLink, in: all) { value, range, _ in
            guard let target = value as? String else { return }
            let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            layout.enumerateEnclosingRects(
                forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container
            ) { frame, _ in links.append(.init(frame: frame, target: target)) }
        }

        let image = NSImage(size: size)
        HTMLBlockLinks(links).attach(to: image)
        image.cacheMode = .never
        image.addRepresentation(
            NSCustomImageRep(size: size, flipped: true) { _ in
                // The storage owns the layout, so the drawing keeps it alive.
                let glyphs = withExtendedLifetime(storage) { layout.glyphRange(for: container) }
                layout.drawBackground(forGlyphRange: glyphs, at: .zero)
                layout.drawGlyphs(forGlyphRange: glyphs, at: .zero)
                return true
            })
        return image
    }

    /// The link under a point of an editor, if an HTML block is drawn there.
    @MainActor
    static func link(at point: NSPoint, in view: NSTextView) -> String? {
        guard let layout = view.textLayoutManager, let content = layout.textContentManager,
            let storage = view.textStorage
        else { return nil }
        let origin = view.textContainerOrigin
        let inContainer = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        guard let fragment = layout.textLayoutFragment(for: inContainer), let line = fragment.textLineFragments.first
        else { return nil }
        let range = NSRange(
            location: content.offset(from: layout.documentRange.location, to: fragment.rangeInElement.location),
            length: content.offset(from: fragment.rangeInElement.location, to: fragment.rangeInElement.endLocation))
        var target: String?
        // The engine's name for the image of a block.
        storage.enumerateAttribute(.init("LatexRenderedImage"), in: range) { value, _, stop in
            guard let image = value as? NSImage, let links = HTMLBlockLinks.of(image) else { return }
            let frame = fragment.layoutFragmentFrame
            let bounds = line.typographicBounds
            let top = frame.minY + bounds.minY + (bounds.height - image.size.height) / 2
            target = links.target(at: NSPoint(x: inContainer.x - frame.minX - bounds.minX, y: inContainer.y - top))
            stop.pointee = true
        }
        return target
    }
}

extension NSAttributedString.Key {
    static let htmlLink = NSAttributedString.Key("RunaHTMLLink")
}
