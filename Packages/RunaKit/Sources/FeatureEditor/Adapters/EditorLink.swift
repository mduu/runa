import AppKit
@preconcurrency import MarkdownEngine
import SwiftUI

/// Connects a document with the editor that shows it. Each document has its own names for the engine's
/// notifications, so that a command never reaches the editor of a different window.
@MainActor
final class EditorLink {
    let bus: MarkdownEditorBus
    /// The window that shows the document.
    weak var window: NSWindow?

    init() {
        let id = UUID().uuidString
        func name(_ suffix: String) -> Notification.Name { .init("com.marcduerst.runa.editor.\(suffix).\(id)") }
        bus = MarkdownEditorBus(
            applyBoldRequest: name("bold"), applyItalicRequest: name("italic"), findScrollToRange: name("scroll"),
            findClearHighlights: name("clear"), findQuery: name("find"), findResults: name("results"),
            replaceCurrent: name("replace"), replaceAll: name("replaceAll"))
    }

    func post(_ name: Notification.Name?, _ info: [String: Any] = [:]) {
        guard let name else { return }
        NotificationCenter.default.post(name: name, object: nil, userInfo: info)
    }

    /// Scrolls to a range and marks it for a moment.
    func flash(_ range: NSRange) {
        post(bus.findScrollToRange, ["range": range, "currentIndex": 0, "allRanges": [range]])
        Task {
            try? await Task.sleep(for: .seconds(1))
            post(bus.findClearHighlights)
        }
    }

    /// The engine's text view. Its API does not offer a few things that Runa needs.
    var liveView: NSTextView? { find(EngineTextView.isEngineView) }

    var sourceView: NSTextView? { find { $0.delegate is SourceEditor.Coordinator } }

    private func find(_ matches: @escaping (NSTextView) -> Bool) -> NSTextView? {
        func search(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView, matches(text) { return text }
            return view.subviews.lazy.compactMap(search).first
        }
        return window?.contentView.flatMap(search)
    }

    func placeCaret(inCode code: String) {
        guard let view = liveView else { return }
        let range = (view.string as NSString).range(of: code)
        guard range.location != NSNotFound else { return }
        view.window?.makeFirstResponder(view)
        view.setSelectedRange(NSRange(location: range.location, length: 0))
    }
}

/// Tells the link in which window the document is.
struct WindowReader: NSViewRepresentable {
    let link: EditorLink

    func makeNSView(context: Context) -> NSView { Reader(link: link) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Reader: NSView {
        private let link: EditorLink

        init(link: EditorLink) {
            self.link = link
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func viewDidMoveToWindow() {
            if let window { link.window = window }
        }
    }
}

extension DocumentModel {
    public func bold() { link.post(link.bus.applyBoldRequest) }
    public func italic() { link.post(link.bus.applyItalicRequest) }
}
