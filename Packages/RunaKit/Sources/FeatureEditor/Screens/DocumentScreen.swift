import DesignSystem
import RunaCore
import SwiftUI

/// The open document with its banners (container). `blockOverlay` draws over a code block, for example a diagram.
public struct DocumentScreen<BlockOverlay: View>: View {
    @Bindable private var model: DocumentModel
    private let appearance: EditorAppearance
    private let openLink: (String) -> Void
    private let askClaude: (() -> Void)?
    private let blockOverlay: (CodeBlock) -> BlockOverlay
    @State private var showsChanges = false

    public init(
        model: DocumentModel, appearance: EditorAppearance, openLink: @escaping (String) -> Void,
        askClaude: (() -> Void)? = nil,
        @ViewBuilder blockOverlay: @escaping (CodeBlock) -> BlockOverlay
    ) {
        self.model = model
        self.appearance = appearance
        self.openLink = openLink
        self.askClaude = askClaude
        self.blockOverlay = blockOverlay
    }

    public var body: some View {
        VStack(spacing: 0) {
            banner
            if let document = model.document {
                if model.isFindPresented, model.mode == .live {
                    FindBar(link: model.link, isEditable: !model.isReadOnly) { model.isFindPresented = false }
                }
                editor(document).id(model.editorID)
                    .overlay {
                        if !model.changedLines.isEmpty {
                            ChangeMarks(
                                link: model.link, lines: model.changedLines,
                                offset: model.mode == .live ? (model.frontmatterBlock as NSString).length : 0
                            )
                            .accessibilityHidden(true)
                        }
                    }
                    .task(id: ChangeKey(old: model.textBeforeClaude, new: model.text)) {
                        await model.findChangedLines()
                    }
            }
        }
        .background(RunaColor.surfacePrimary)
        .background(WindowReader(link: model.link))
        .reportsUndo(to: model.link)
        .sheet(isPresented: $showsChanges) { changes }
    }

    private struct ChangeKey: Equatable {
        let old: String?
        let new: String?

        init(old: String?, new: String) {
            self.old = old
            self.new = old == nil ? nil : new
        }
    }

    @ViewBuilder private func editor(_ document: DocumentID) -> some View {
        switch model.mode {
        case .live:
            LivePreviewEditor(
                link: model.link, document: document, editorID: model.editorID,
                parts: Frontmatter(model.text, block: model.frontmatterBlock),
                isEditable: !model.isReadOnly, appearance: appearance,
                scrollRequest: model.scrollRequest, initialOffset: model.scrollOffsets[document.url.path],
                editBody: { model.editBody($0, of: document) },
                persistOffset: { offset in
                    if let path = model.document?.url.path { model.scrollOffsets[path] = offset }
                }, openLink: openLink,
                askClaude: askClaude, blockOverlay: blockOverlay)
        case .source:
            SourceEditor(
                text: model.text, isEditable: !model.isReadOnly, appearance: appearance,
                scrollRequest: model.scrollRequest, isFindPresented: model.isFindPresented,
                edit: { model.edit($0, of: document) })
        }
    }

    @ViewBuilder private var banner: some View {
        switch model.banner {
        case .changedOnDisk:
            BannerView(
                symbol: "exclamationmark.triangle", message: "The file changed on disk while you edited it."
            ) {
                Button("Show Changes") { showsChanges = true }
                Button("Keep Mine") { Task { await model.keepMine() } }
                Button("Take Theirs") { Task { await model.takeTheirs() } }
            }
        case .deletedOnDisk:
            BannerView(symbol: "trash", message: "The file is not on disk anymore.") {
                Button("Save Again") { Task { await model.saveAgain() } }
                Button("Close") { model.discard() }
            }
        case .notUTF8:
            BannerView(symbol: "lock", message: "The file is not UTF-8. Runa opened it read-only.") {}
        case .tookTheirs:
            BannerView(symbol: "arrow.uturn.backward", message: "You see the version from disk.") {
                Button("Restore My Text") { model.restoreMine() }
                Button("Dismiss") { model.dismissBanner() }
            }
        case .saveFailed(let message):
            BannerView(symbol: "exclamationmark.triangle", message: "Runa could not save the file. \(message)") {
                Button("Try Again") { Task { await model.save() } }
            }
        case nil: EmptyView()
        }
    }

    private var changes: some View {
        ChangesScreen(
            title: String(localized: "Two versions of this file"),
            subtitle: String(localized: "From the disk to your text"),
            before: model.textOnDisk, after: model.text, appearance: appearance, close: { showsChanges = false }
        )
        .frame(minWidth: 720, idealWidth: 860, minHeight: 480, idealHeight: 640)
    }
}
