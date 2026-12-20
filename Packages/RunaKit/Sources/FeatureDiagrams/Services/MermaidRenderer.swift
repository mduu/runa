import Foundation
import Platform
import RunaCore
import WebKit

public enum DiagramError: LocalizedError, Equatable {
    /// Mermaid's own message.
    case invalid(String)
    case timedOut
    case missingRenderer

    public var errorDescription: String? {
        switch self {
        case .invalid(let message): message
        case .timedOut: String(localized: "The diagram took too long to draw.")
        case .missingRenderer: String(localized: "The diagram renderer is missing.")
        }
    }
}

/// Draws Mermaid diagrams in a hidden web view without network access (specs/architecture.md §7).
///
/// The page has no origin and a content security policy that allows no load. The bundled script is injected by
/// WebKit. The diagram source is passed as data, never as part of a script.
@MainActor
public final class MermaidRenderer: DiagramRendering {
    private static let page = """
        <!doctype html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" \
        content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; font-src data:">
        <style>html,body{margin:0;background:transparent}#host{position:absolute;left:0;top:0}</style></head>
        <body><div id="host"></div></body></html>
        """

    private static let script = """
        mermaid.initialize({startOnLoad: false, securityLevel: 'strict', suppressErrorRendering: true,
            theme: isDark ? 'dark' : 'neutral', fontFamily: '-apple-system, sans-serif'});
        const host = document.getElementById('host');
        host.replaceChildren();
        const result = await mermaid.render('diagram', source);
        host.innerHTML = result.svg;
        const svg = host.querySelector('svg');
        const box = svg.viewBox.baseVal;
        const width = Math.ceil(box.width), height = Math.ceil(box.height);
        svg.style.maxWidth = 'none';
        svg.setAttribute('width', width);
        svg.setAttribute('height', height);
        return [width, height];
        """

    private var webView: WKWebView?
    private let guardian = NavigationGuard()
    private var cache: [DiagramRequest: RenderedDiagram] = [:]
    private var order: [DiagramRequest] = []
    private var last: Task<Void, Never>?
    private var release: Task<Void, Never>?
    private let timeout: Duration

    public init(timeout: Duration = .seconds(8)) {
        self.timeout = timeout
    }

    public func cached(_ request: DiagramRequest) -> RenderedDiagram? { cache[request] }

    public func render(_ request: DiagramRequest) async throws -> RenderedDiagram {
        if let diagram = cache[request] { return diagram }
        // One at a time: they share the web view.
        let previous = last
        let task = Task { () throws -> RenderedDiagram in
            await previous?.value
            if let diagram = self.cache[request] { return diagram }
            return try await self.drawWithTimeout(request)
        }
        last = Task { _ = try? await task.value }
        let diagram = try await task.value
        remember(diagram, for: request)
        return diagram
    }

    private func remember(_ diagram: RenderedDiagram, for request: DiagramRequest) {
        if cache.updateValue(diagram, forKey: request) == nil { order.append(request) }
        if order.count > 80 { cache[order.removeFirst()] = nil }
        release?.cancel()
        release = Task {
            try? await Task.sleep(for: .seconds(60))
            if !Task.isCancelled { webView = nil }
        }
    }

    private func drawWithTimeout(_ request: DiagramRequest) async throws -> RenderedDiagram {
        try await withCheckedThrowingContinuation { continuation in
            let once = Once(continuation)
            let timer = Task {
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                // A page that hangs is thrown away.
                webView = nil
                once.resume(with: .failure(DiagramError.timedOut))
            }
            Task {
                do {
                    let diagram = try await draw(request)
                    once.resume(with: .success(diagram))
                } catch {
                    once.resume(with: .failure(error))
                }
                timer.cancel()
            }
        }
    }

    private func draw(_ request: DiagramRequest) async throws -> RenderedDiagram {
        let view = try await readyWebView()
        let result: Any?
        do {
            result = try await view.callAsyncJavaScript(
                Self.script, arguments: ["source": request.source, "isDark": request.isDark], contentWorld: .page)
        } catch {
            let info = (error as NSError).userInfo
            throw DiagramError.invalid(
                info["WKJavaScriptExceptionMessage"] as? String ?? error.localizedDescription)
        }
        guard let sides = result as? [Double], sides.count == 2, sides[0] > 0, sides[1] > 0 else {
            throw DiagramError.invalid(String(localized: "The diagram is empty."))
        }
        let size = CGSize(width: min(sides[0], 8000), height: min(sides[1], 8000))
        view.frame = CGRect(origin: .zero, size: size)
        let configuration = WKPDFConfiguration()
        configuration.rect = CGRect(origin: .zero, size: size)
        configuration.allowTransparentBackground = true
        return RenderedDiagram(pdf: try await view.pdf(configuration: configuration), size: size)
    }

    private func readyWebView() async throws -> WKWebView {
        if let webView { return webView }
        guard let url = Bundle.module.url(forResource: "mermaid.min", withExtension: "js", subdirectory: "mermaid"),
            let source = try? String(contentsOf: url, encoding: .utf8)
        else { throw DiagramError.missingRenderer }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addUserScript(
            WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        // WebKit's filters know no alternation, so each scheme is a rule.
        let blocked = ["^https?:", "^wss?:", "^ftp:", "^file:"].map {
            #"{"trigger":{"url-filter":"\#($0)"},"action":{"type":"block"}}"#
        }
        let rules = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "block-every-load", encodedContentRuleList: "[" + blocked.joined(separator: ",") + "]")
        if let rules { configuration.userContentController.add(rules) }
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1200, height: 900), configuration: configuration)
        view.underPageBackgroundColor = .clear
        view.navigationDelegate = guardian
        try await guardian.load(Self.page, in: view)
        webView = view
        return view
    }
}

/// Resumes a continuation one time.
@MainActor
private final class Once {
    private var continuation: CheckedContinuation<RenderedDiagram, any Error>?

    init(_ continuation: CheckedContinuation<RenderedDiagram, any Error>) { self.continuation = continuation }

    func resume(with result: Result<RenderedDiagram, any Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }
}

/// Loads the one page and allows no other navigation.
@MainActor
private final class NavigationGuard: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, any Error>?
    private var isLoading = false

    func load(_ html: String, in view: WKWebView) async throws {
        isLoading = true
        defer { isLoading = false }
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            view.loadHTMLString(html, baseURL: nil)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        isLoading && action.request.url?.absoluteString == "about:blank" ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) { finish(nil) }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
        finish(error)
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error
    ) { finish(error) }

    private func finish(_ error: (any Error)?) {
        if let error { continuation?.resume(throwing: error) } else { continuation?.resume() }
        continuation = nil
    }
}
