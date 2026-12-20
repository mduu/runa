import Foundation

extension URL {
    /// The real path as FSEvents and git report it (`/private/var/…`, not `/var/…`).
    public var canonical: URL {
        guard let resolved = realpath(path, nil) else { return standardizedFileURL }
        defer { free(resolved) }
        return URL(fileURLWithPath: String(cString: resolved), isDirectory: hasDirectoryPath)
    }
}
