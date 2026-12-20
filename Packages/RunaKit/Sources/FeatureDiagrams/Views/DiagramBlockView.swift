import AppKit
import DesignSystem
import RunaCore
import SwiftUI

/// Draws a diagram over its code block. Until the diagram is ready, the code stays visible (container).
public struct DiagramBlockView: View {
    private let source: String
    private let renderer: MermaidRenderer
    private let zoom: () -> Void
    private let edit: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var image: NSImage?
    @State private var errorMessage: String?
    @State private var isHovering = false

    public init(
        source: String, renderer: MermaidRenderer, zoom: @escaping () -> Void, edit: @escaping () -> Void
    ) {
        self.source = source
        self.renderer = renderer
        self.zoom = zoom
        self.edit = edit
    }

    private var request: DiagramRequest { DiagramRequest(source: source, isDark: colorScheme == .dark) }

    public var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let image {
                picture(image).transition(.opacity)
            } else if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .padding(6)
                    .background(.background, in: RoundedRectangle(cornerRadius: 4))
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .task(id: request) { await load() }
    }

    private func picture(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: image.size.width, maxHeight: image.size.height)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator.opacity(0.5)))
            .contentShape(Rectangle())
            .onTapGesture(count: 2, perform: zoom)
            .overlay(alignment: .topTrailing) { buttons.opacity(isHovering ? 1 : 0) }
            .onHover { isHovering = $0 }
            .accessibilityLabel("Diagram")
    }

    private var buttons: some View {
        HStack(spacing: 4) {
            Button(action: zoom) { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help("Zoom")
            Button(action: edit) { Image(systemName: "pencil") }.help("Edit Source")
        }
        .controlSize(.small)
        .padding(6)
    }

    private func load() async {
        let request = request
        if let diagram = renderer.cached(request) {
            image = NSImage(data: diagram.pdf)
            return
        }
        do {
            let diagram = try await renderer.render(request)
            guard !Task.isCancelled else { return }
            errorMessage = nil
            withAnimation(.easeOut(duration: 0.2)) { image = NSImage(data: diagram.pdf) }
        } catch {
            guard !Task.isCancelled else { return }
            image = nil
            errorMessage = error.localizedDescription
        }
    }
}

/// A diagram in a window of its own: pinch or ⌘+ to zoom, scroll to move.
public struct DiagramZoomView: View {
    private let source: String
    private let renderer: MermaidRenderer
    @Environment(\.colorScheme) private var colorScheme
    @State private var image: NSImage?
    @State private var errorMessage: String?
    @State private var command: ZoomCommand?

    public init(source: String, renderer: MermaidRenderer) {
        self.source = source
        self.renderer = renderer
    }

    public var body: some View {
        Group {
            if let image {
                ZoomableImage(image: image, command: command)
            } else if let errorMessage {
                ContentUnavailableView(
                    "No diagram", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
            } else {
                Color.clear
            }
        }
        .frame(minWidth: 500, minHeight: 360)
        .background(Color(nsColor: .textBackgroundColor))
        .toolbar {
            Button("Zoom Out", systemImage: "minus.magnifyingglass") { command = ZoomCommand(.out) }
                .keyboardShortcut("-")
            Button("Fit", systemImage: "arrow.up.left.and.down.right.magnifyingglass") { command = ZoomCommand(.fit) }
                .keyboardShortcut("0")
            Button("Zoom In", systemImage: "plus.magnifyingglass") { command = ZoomCommand(.in) }
                .keyboardShortcut("+")
        }
        .task(id: colorScheme) {
            do {
                let request = DiagramRequest(source: source, isDark: colorScheme == .dark)
                image = NSImage(data: try await renderer.render(request).pdf)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct ZoomCommand: Equatable {
    enum Kind { case `in`, out, fit }
    let id = UUID()
    let kind: Kind
    init(_ kind: Kind) { self.kind = kind }
}

private struct ZoomableImage: NSViewRepresentable {
    let image: NSImage
    let command: ZoomCommand?

    final class Coordinator { var last: ZoomCommand? }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.contentView = CenteringClipView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.1
        scrollView.maxMagnification = 6
        scrollView.documentView = NSImageView(image: image)
        DispatchQueue.main.async { fit(scrollView) }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if let view = scrollView.documentView as? NSImageView, view.image !== image {
            view.image = image
            view.setFrameSize(image.size)
        }
        guard let command, command != context.coordinator.last else { return }
        context.coordinator.last = command
        let center = NSPoint(x: scrollView.documentVisibleRect.midX, y: scrollView.documentVisibleRect.midY)
        switch command.kind {
        case .in: scrollView.animator().setMagnification(scrollView.magnification * 1.25, centeredAt: center)
        case .out: scrollView.animator().setMagnification(scrollView.magnification / 1.25, centeredAt: center)
        case .fit: fit(scrollView)
        }
    }

    private func fit(_ scrollView: NSScrollView) {
        scrollView.documentView?.setFrameSize(image.size)
        scrollView.magnify(toFit: CGRect(origin: .zero, size: image.size).insetBy(dx: -20, dy: -20))
    }
}

/// Keeps a small diagram in the middle.
private final class CenteringClipView: NSClipView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        drawsBackground = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func constrainBoundsRect(_ proposed: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposed)
        guard let size = documentView?.frame.size else { return rect }
        if rect.width > size.width { rect.origin.x = (size.width - rect.width) / 2 }
        if rect.height > size.height { rect.origin.y = (size.height - rect.height) / 2 }
        return rect
    }
}
