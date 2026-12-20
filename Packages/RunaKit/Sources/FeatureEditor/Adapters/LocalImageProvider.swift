import AppKit
@preconcurrency import MarkdownEngine
import Platform
import RunaCore

/// Images from the document's working copy. Nothing from the web, nothing from outside the folder.
struct LocalImageProvider: EmbeddedImageProvider {
    let document: DocumentID

    private final class Cache: @unchecked Sendable {
        let images = NSCache<NSString, NSImage>()  // thread safe by its documentation
    }
    private static let cache = Cache()

    static func url(for target: String, in document: DocumentID) -> URL? {
        guard URL(string: target)?.scheme == nil else { return nil }
        let path = target.split(separator: " ").first.map(String.init) ?? target
        guard case .file(let url, _) = MarkdownLink.resolve(path, from: document) else { return nil }
        let real = url.canonical
        return real.path.hasPrefix(document.root.canonical.path + "/") ? real : nil
    }

    func image(for reference: EmbeddedImageRequest) -> NSImage? {
        guard let url = Self.url(for: reference.name, in: document),
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
            let modified = values.contentModificationDate
        else { return nil }
        let key = "\(url.path)|\(modified.timeIntervalSince1970)" as NSString
        if let image = Self.cache.images.object(forKey: key) { return image }
        guard let image = NSImage(contentsOf: url), image.size.width > 0 else { return nil }
        Self.cache.images.setObject(image, forKey: key)
        return image
    }

    func fingerprint() -> AnyHashable { document }
}
