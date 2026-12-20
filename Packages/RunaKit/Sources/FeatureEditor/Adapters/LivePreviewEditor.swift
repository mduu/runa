import AppKit
import DesignSystem
@preconcurrency import MarkdownEngine
@preconcurrency import MarkdownEngineCodeBlocks
import RunaCore
import SwiftUI

/// The live preview. Only this folder knows the engine (specs/architecture.md §6.3).
struct LivePreviewEditor<BlockOverlay: View>: View {
    let link: EditorLink
    let document: DocumentID
    let editorID: UUID
    let parts: Frontmatter
    let isEditable: Bool
    let appearance: EditorAppearance
    let scrollRequest: DocumentModel.ScrollRequest?
    let initialOffset: CGFloat?
    /// Gets the text below the frontmatter. The engine keeps the first closure, so it must not capture any text.
    let editBody: (String) -> Void
    let persistOffset: (CGFloat) -> Void
    let openLink: (String) -> Void
    /// `nil` without Claude Code.
    let askClaude: (() -> Void)?
    @ViewBuilder let blockOverlay: (CodeBlock) -> BlockOverlay

    @State private var blocks: [CodeBlockSelection] = []
    @State private var links = LinkClickMonitor()

    /// Room beside the text, also in a narrow window.
    private static var margin: CGFloat { 28 }

    var body: some View {
        GeometryReader { proxy in
            editor(columnWidth: min(appearance.columnWidth, max(200, proxy.size.width - 2 * Self.margin)))
        }
    }

    private func editor(columnWidth: CGFloat) -> some View {
        NativeTextViewWrapper(
            text: Binding(get: { parts.body }, set: { [editBody] in editBody($0) }),
            configuration: configuration(columnWidth: columnWidth),
            fontName: NSFont.systemFont(ofSize: 13).fontName,
            fontSize: appearance.fontSize,
            documentId: editorID.uuidString,
            isEditable: isEditable,
            // What the click monitor does not see still goes through Runa's link rules.
            onLinkClick: { [openLink] target in openLink(target) },
            onBuildContextMenu: { [askClaude] menu, _ in Self.adapted(menu, askClaude: askClaude) },
            onCodeBlockSelectionChange: { blocks = $0 },
            header: parts.block.isEmpty
                ? nil
                : AnyView(
                    FrontmatterView(frontmatter: parts).frame(maxWidth: columnWidth).padding(.top, 20)),
            headerCollapsedHeight: 0,
            onPersistScrollOffset: { _, offset in persistOffset(offset) },
            restoreScrollOffset: { _ in initialOffset }
        )
        .overlay(alignment: .topLeading) {
            ForEach(blocks.filter { $0.rect.height > 0 }) { block in
                blockOverlay(
                    CodeBlock(id: block.id, language: block.language ?? "", code: block.code) {
                        link.placeCaret(inCode: block.code)
                    }
                )
                .frame(width: block.rect.width, height: block.rect.height)
                .offset(x: block.rect.minX, y: block.rect.minY)
            }
        }
        .clipped()
        .onAppear {
            links.start(in: link, openLink: openLink)
            scroll(to: scrollRequest, bodyOffset: (parts.block as NSString).length)
        }
        .onDisappear { links.stop() }
        .onChange(of: scrollRequest) { _, request in
            scroll(to: request, bodyOffset: (parts.block as NSString).length)
        }
    }

    /// AppKit's *Open Link* opens every scheme, so it goes. The writing tools come first.
    private static func adapted(_ menu: NSMenu, askClaude: (() -> Void)?) -> NSMenu {
        for item in menu.items {
            let action = item.action.map(NSStringFromSelector) ?? ""
            if action.localizedCaseInsensitiveContains("openLink") { menu.removeItem(item) }
        }
        if let askClaude {
            menu.insertItem(ClosureMenuItem(title: String(localized: "Rewrite with Claude…"), run: askClaude), at: 0)
            menu.insertItem(.separator(), at: 1)
        }
        return menu
    }

    private func configuration(columnWidth: CGFloat) -> MarkdownEditorConfiguration {
        MarkdownEditorConfiguration(
            theme: MarkdownEditorTheme(
                headingMarker: .secondaryLabelColor, link: RunaNSColor.brandPrimary,
                incompleteLink: RunaNSColor.brandPrimary, findMatchHighlight: RunaNSColor.findMatch,
                findCurrentMatchHighlight: RunaNSColor.findCurrentMatch),
            services: MarkdownEditorServices(
                images: LocalImageProvider(document: document), syntaxHighlighter: EditorServices.highlighter,
                bus: link.bus, html: HTMLRenderer(document: document)),
            // Helpers that type characters of their own stay off: an edit changes only what the user typed.
            lists: ListStyle(helpersEnabled: true, autoClosePairsEnabled: false),
            textInsets: TextInsets(horizontal: 0, vertical: 24),
            readingWidth: columnWidth,
            spellChecking: SpellCheckingPolicy(
                continuousSpellChecking: false, grammarChecking: false, automaticSpellingCorrection: false,
                automaticQuoteSubstitution: false),
            extensions: [StrikethroughExtension()] + HTMLTagExtension.all)
    }

    private func scroll(to request: DocumentModel.ScrollRequest?, bodyOffset: Int) {
        guard let request else { return }
        let range = NSRange(location: max(0, request.range.location - bodyOffset), length: request.range.length)
        Task {
            // The text of a document that just opened needs its layout first.
            try? await Task.sleep(for: .milliseconds(120))
            link.flash(range)
        }
    }
}

/// A menu item that runs a closure.
private final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void

    init(title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(runClosure), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func runClosure() { run() }
}

/// What all editors share.
@MainActor
enum EditorServices {
    static let highlighter = HighlightJSBridge(
        lightBackground: RunaNSColor.codeBackgroundLight, darkBackground: RunaNSColor.codeBackgroundDark)
}

@MainActor
enum EngineTextView {
    /// The engine's view class is internal, its delegate class is not.
    static func isEngineView(_ view: NSView) -> Bool {
        (view as? NSTextView)?.delegate is NativeTextViewCoordinator
    }
}

/// Routes link clicks to Runa: ⌘-click, or a plain click in a read-only document, follows a link. A plain click in
/// an editable document places the caret. The engine would open every link with the system.
@MainActor
final class LinkClickMonitor {
    private var monitor: Any?

    func start(in link: EditorLink, openLink: @escaping (String) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak link] event in
            MainActor.assumeIsolated {
                event.window === link?.window && Self.handle(event, openLink: openLink)
            } ? nil : event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// `true` when the click is done.
    private static func handle(_ event: NSEvent, openLink: (String) -> Void) -> Bool {
        guard event.clickCount == 1, let window = event.window, let content = window.contentView,
            let view = content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? .zero)
                as? NSTextView,
            EngineTextView.isEngineView(view)
        else { return false }
        let point = view.convert(event.locationInWindow, from: nil)
        if event.modifierFlags.contains(.command) || !view.isEditable,
            let target = HTMLRenderer.link(at: point, in: view)
        {
            openLink(target)
            return true
        }
        guard let index = characterIndex(at: point, in: view),
            let target = MarkdownLink.target(at: index, in: view.string)
        else { return false }
        if event.modifierFlags.contains(.command) || !view.isEditable {
            openLink(target)
            return true
        }
        guard event.modifierFlags.isDisjoint(with: [.shift, .option, .control]) else { return false }
        // A drag that starts on a link selects text as usual.
        let next = window.nextEvent(
            matching: [.leftMouseUp, .leftMouseDragged], until: .distantFuture, inMode: .eventTracking,
            dequeue: false)
        guard next?.type == .leftMouseUp else { return false }
        _ = window.nextEvent(matching: .leftMouseUp, until: .now, inMode: .eventTracking, dequeue: true)
        window.makeFirstResponder(view)
        view.setSelectedRange(NSRange(location: index, length: 0))
        return true
    }

    /// The character under the point, or `nil` beside the text.
    private static func characterIndex(at point: NSPoint, in view: NSTextView) -> Int? {
        guard let layout = view.textLayoutManager, let content = layout.textContentManager else { return nil }
        let length = (view.string as NSString).length
        let insertion = view.characterIndexForInsertion(at: point)
        let inContainer = CGPoint(
            x: point.x - view.textContainerOrigin.x, y: point.y - view.textContainerOrigin.y)
        for index in [insertion, insertion - 1] where index >= 0 && index < length {
            guard let start = content.location(layout.documentRange.location, offsetBy: index),
                let end = content.location(start, offsetBy: 1), let range = NSTextRange(location: start, end: end)
            else { continue }
            var hit = false
            layout.enumerateTextSegments(in: range, type: .standard, options: []) { _, frame, _, _ in
                hit = frame.contains(inContainer)
                return !hit
            }
            if hit { return index }
        }
        return nil
    }
}
