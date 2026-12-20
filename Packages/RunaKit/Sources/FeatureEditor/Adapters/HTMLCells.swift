import AppKit

/// An image in an HTML block.
final class PictureCell: NSTextAttachmentCell {
    private let picture: NSImage
    private let size: NSSize

    init(_ picture: NSImage, size: NSSize) {
        (self.picture, self.size) = (picture, size)
        super.init()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override nonisolated func cellSize() -> NSSize { size }

    override func draw(withFrame frame: NSRect, in view: NSView?) {
        picture.draw(
            in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
}

/// The name of an image that Runa does not load, because it lies on the web or is not there.
final class LabelCell: NSTextAttachmentCell {
    private let label: NSAttributedString
    private let size: NSSize

    init(_ label: NSAttributedString, maxWidth: CGFloat) {
        self.label = label
        let text = label.size()
        size = NSSize(width: min(ceil(text.width) + 14, maxWidth), height: ceil(text.height) + 6)
        super.init()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override nonisolated func cellSize() -> NSSize { size }
    override nonisolated func cellBaselineOffset() -> NSPoint { NSPoint(x: 0, y: -5) }

    override func draw(withFrame frame: NSRect, in view: NSView?) {
        let shape = NSBezierPath(roundedRect: frame.insetBy(dx: 1.5, dy: 0.5), xRadius: 5, yRadius: 5)
        NSColor.quaternaryLabelColor.setStroke()
        shape.stroke()
        label.draw(
            with: frame.insetBy(dx: 7, dy: 3), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

/// `<hr>`
final class LineCell: NSTextAttachmentCell {
    private let width: CGFloat

    init(width: CGFloat) {
        self.width = width
        super.init()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override nonisolated func cellSize() -> NSSize { NSSize(width: width, height: 9) }

    override func draw(withFrame frame: NSRect, in view: NSView?) {
        NSColor.separatorColor.setFill()
        NSRect(x: frame.minX, y: frame.midY, width: frame.width, height: 1).fill()
    }
}
