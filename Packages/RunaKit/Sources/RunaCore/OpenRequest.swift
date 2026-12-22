import Foundation

/// What another program asks Runa to show: a folder, or a file at a line or at a heading.
public struct OpenRequest: Equatable, Sendable {
    public static let scheme = "runa"

    public let file: URL
    /// From 1, as programs print it.
    public let line: Int?
    /// The anchor of a heading.
    public let heading: String?

    public init(file: URL, line: Int? = nil, heading: String? = nil) {
        self.file = file
        self.line = line
        self.heading = heading
    }

    /// Reads a file URL, or `runa://open?path=<absolute path>&line=<n>&heading=<anchor>` from the `runa` command.
    /// The URL is untrusted: each program and each web page can send one. It can only name what Runa shows.
    public init?(_ url: URL) {
        if url.isFileURL {
            self.init(file: url)
            return
        }
        guard url.scheme == Self.scheme, url.host() == "open",
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
            let path = items.first(where: { $0.name == "path" })?.value, path.hasPrefix("/")
        else { return nil }
        let value: (String) -> String? = { name in items.first { $0.name == name }?.value }
        self.init(
            file: URL(fileURLWithPath: path),
            line: value("line").flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil },
            heading: value("heading").flatMap { $0.isEmpty ? nil : $0 })
    }
}
