import AppKit
import DesignSystem
import SwiftUI

/// The source mode: a plain text view with light colours. No engine involved.
struct SourceEditor: NSViewRepresentable {
    let text: String
    let isEditable: Bool
    let appearance: EditorAppearance
    let scrollRequest: DocumentModel.ScrollRequest?
    let isFindPresented: Bool
    let edit: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(edit: edit) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let view = scrollView.documentView as? NSTextView else { return scrollView }
        view.delegate = context.coordinator
        scrollView.contentView.postsBoundsChangedNotifications = true
        view.isRichText = false
        view.allowsUndo = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        view.drawsBackground = false
        scrollView.drawsBackground = false
        view.string = text
        context.coordinator.view = view
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let view = scrollView.documentView as? NSTextView else { return }
        let coordinator = context.coordinator
        coordinator.edit = edit
        view.isEditable = isEditable
        let side = max(28, (scrollView.contentSize.width - appearance.columnWidth) / 2)
        if view.textContainerInset.width != side { view.textContainerInset = NSSize(width: side, height: 24) }
        if view.string != text {
            // A text from outside (Claude, another app) keeps the reader's place.
            let selection = view.selectedRange()
            let offset = scrollView.contentView.bounds.origin
            view.string = text
            let length = (text as NSString).length
            view.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
            coordinator.fontSize = 0
            DispatchQueue.main.async {
                scrollView.contentView.scroll(to: offset)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }
        if coordinator.fontSize != appearance.fontSize {
            coordinator.fontSize = appearance.fontSize
            coordinator.restyle()
        }
        if let request = scrollRequest, request != coordinator.lastScroll,
            NSMaxRange(request.range) <= (text as NSString).length
        {
            coordinator.lastScroll = request
            DispatchQueue.main.async {
                view.scrollRangeToVisible(request.range)
                view.showFindIndicator(for: request.range)
            }
        }
        if isFindPresented != coordinator.isFindPresented {
            coordinator.isFindPresented = isFindPresented
            let item = NSMenuItem()
            let action: NSTextFinder.Action = isFindPresented ? .showReplaceInterface : .hideFindInterface
            item.tag = action.rawValue
            view.performTextFinderAction(item)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var edit: (String) -> Void
        weak var view: NSTextView?
        var fontSize = 0.0
        var lastScroll: DocumentModel.ScrollRequest?
        var isFindPresented = false
        private var pending: Task<Void, Never>?

        init(edit: @escaping (String) -> Void) { self.edit = edit }

        func textDidChange(_ notification: Notification) {
            guard let view else { return }
            edit(view.string)
            pending?.cancel()
            // Large documents are coloured when the typing pauses.
            guard view.string.utf16.count > 60_000 else { return restyle() }
            pending = Task {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { restyle() }
            }
        }

        func restyle() {
            guard let view, let storage = view.textStorage else { return }
            let size = fontSize * 0.9
            let font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
            let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
            storage.beginEditing()
            storage.setAttributes(base, range: NSRange(location: 0, length: storage.length))
            for span in SourceStyler.spans(in: view.string) {
                storage.addAttributes(attributes(span.style, size: size), range: span.range)
            }
            storage.endEditing()
            view.typingAttributes = base
        }

        private func attributes(_ style: SourceStyler.Style, size: Double) -> [NSAttributedString.Key: Any] {
            switch style {
            case .heading:
                [
                    .font: NSFont.monospacedSystemFont(ofSize: size, weight: .bold),
                    .foregroundColor: RunaNSColor.brandPrimary,
                ]
            case .marker, .code: [.foregroundColor: NSColor.secondaryLabelColor]
            case .link: [.foregroundColor: RunaNSColor.brandPrimary]
            }
        }
    }
}
