import Foundation

/// Where new versions come from.
public protocol ReleaseFetching: Sendable {
    /// The newest finished release (`nil`: none with a disk image).
    func latestRelease() async throws -> AppRelease?
}

/// Runa's public GitHub releases; no token needed (60 requests an hour per address are plenty).
public struct GitHubReleaseFetcher: ReleaseFetching {
    public static let repository = "mduu/runa"
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func latestRelease() async throws -> AppRelease? {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest") else {
            return nil
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Runa-Updater", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }  // no release published yet
        guard (200..<300).contains(status) else { throw UpdateError.server(status) }
        return try Self.decode(data)
    }

    static func decode(_ data: Data) throws -> AppRelease? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(GitHubReleaseResponse.self, from: data).release
    }
}

/// Why an update failed, for the card.
public enum UpdateError: Error, Equatable, Sendable, LocalizedError {
    case server(Int)
    case download(String)
    case notTrusted(String)
    case install(String)
    /// A text waits for a decision of the user. A restart would lose it.
    case unsavedText

    public var errorDescription: String? {
        switch self {
        case .server(let status): String(localized: "GitHub answered with status \(status).")
        case .download(let reason): String(localized: "Runa could not load the update: \(reason)")
        case .notTrusted(let reason):
            String(localized: "Runa did not install the update, because it is not a notarized Runa: \(reason)")
        case .unsavedText:
            String(localized: "A document has text that is not saved. Decide in the document first.")
        case .install(let reason): String(localized: "Runa could not install the update: \(reason)")
        }
    }
}
