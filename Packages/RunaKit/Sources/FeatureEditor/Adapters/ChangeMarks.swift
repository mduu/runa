import AppKit
import DesignSystem
import SwiftUI

/// Draws a bar in the AI colours beside each line that Claude changed. It lies over the visible part of the editor
/// and asks the text view where the lines are, so the engine does not need a change.
struct ChangeMarks: NSViewRepresentable {
    let link: EditorLink
    /// In UTF-16 units of the document, each from the start of a line.
    let lines: [NSRange]
    /// Where the text of the editor begins in the document.
    let offset: Int

    func makeNSView(context: Context) -> ChangeMarksView { ChangeMarksView(link: link) }

    func updateNSView(_ view: ChangeMarksView, context: Context) { view.show(lines, offset: offset) }
}

final class ChangeMarksView: NSView {
    private let link: EditorLink
    private var lines: [NSRange] = []
    private var offset = 0

    init(link: EditorLink) {
        self.link = link
        super.init(frame: .zero)
        let center = NotificationCenter.default
        for name in [
            NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification, NSText.didChangeNotification,
        ] { center.addObserver(self, selector: #selector(editorMoved), name: name, object: nil) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    /// Clicks go to the text.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ lines: [NSRange], offset: Int) {
        self.lines = lines
        self.offset = offset
        // The text view gets the new text and its layout in this turn.
        DispatchQueue.main.async { [weak self] in self?.needsDisplay = true }
    }

    @objc private func editorMoved(_ notification: Notification) {
        guard !lines.isEmpty, let view = notification.object as? NSView, view !== self, view.window === window else {
            return
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let colors = AIAccent.colors.map { NSColor($0) }
        for bar in bars() {
            NSGradient(colors: colors)?
                .draw(in: NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5), angle: 90)
        }
    }

    /// The bars on screen, one for each group of changed lines.
    func bars() -> [NSRect] {
        guard !lines.isEmpty, let view = link.liveView ?? link.sourceView, let layout = view.textLayoutManager,
            let content = layout.textContentManager
        else { return [] }
        let origin = view.textContainerOrigin
        // Not `visibleRect`: it is empty while the window is off the screen.
        let visible = view.enclosingScrollView?.documentVisibleRect ?? view.visibleRect
        let top = layout.textLayoutFragment(for: CGPoint(x: 0, y: max(0, visible.minY - origin.y)))
        var bars: [NSRect] = []
        layout.enumerateTextLayoutFragments(from: top?.rangeInElement.location ?? layout.documentRange.location) {
            let frame = $0.layoutFragmentFrame.offsetBy(dx: 0, dy: origin.y)
            guard frame.minY < visible.maxY else { return false }
            let position = content.offset(from: layout.documentRange.location, to: $0.rangeInElement.location) + offset
            guard lines.contains(where: { $0.contains(position) }), frame.height > 0 else { return true }
            let bar = convert(NSRect(x: origin.x - 14, y: frame.minY, width: 3, height: frame.height), from: view)
            if let last = bars.last, abs(last.maxY - bar.minY) < 1 {
                bars[bars.count - 1] = last.union(bar)
            } else {
                bars.append(bar)
            }
            return true
        }
        return bars
    }
}
