import AppKit
import Observation
import UniformTypeIdentifiers

/// Which app macOS opens Markdown files with. The user decides: Runa changes it only on a click.
@Observable
final class DefaultApp {
    /// The type of Markdown, and what `.md` means on this Mac if an app declares a type of its own.
    static let types: [UTType] = {
        let found = [UTType("net.daringfireball.markdown")] + ["md", "markdown"].map { UTType(filenameExtension: $0) }
        return found.compactMap(\.self).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }()

    private(set) var isRuna = false
    private(set) var currentName: String?
    private(set) var errorMessage: String?

    init() { refresh() }

    func refresh() {
        let apps = Self.types.map { NSWorkspace.shared.urlForApplication(toOpen: $0) }
        isRuna = apps.allSatisfy { app in
            app.flatMap(Bundle.init(url:))?.bundleIdentifier == Bundle.main.bundleIdentifier
        }
        currentName = apps.compactMap(\.self).first { app in
            Bundle(url: app)?.bundleIdentifier != Bundle.main.bundleIdentifier
        }.map { FileManager.default.displayName(atPath: $0.path) }
    }

    func makeRunaDefault() async {
        errorMessage = nil
        do {
            for type in Self.types {
                try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }
}
