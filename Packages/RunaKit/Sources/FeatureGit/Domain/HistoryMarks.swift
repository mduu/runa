/// What the server and the default branch have of a file's history.
public struct HistoryMarks: Equatable, Sendable {
    /// Where the default branch stands: its newest commit in the list.
    public struct Main: Equatable, Sendable, Identifiable {
        public enum Place: Sendable { case both, mac, server }

        public let name: String
        public let place: Place
        public let hash: String
        public var id: String { "\(place)" }
    }

    /// The hashes of commits that are only on this Mac. `nil`: the repository has no server.
    public var unpushed: Set<String>?
    public var main: [Main] = []
    /// The name of the default branch, and how many commits of this file it has that the open branch does not have.
    public var mainName = ""
    public var newerInMain = 0

    public init() {}

    /// - Parameters:
    ///   - mac, server: the commits that the default branch does not have, on this Mac and on the server. `nil`: it is
    ///     not there.
    static func main(_ name: String, in commits: [FileCommit], mac: Set<String>?, server: Set<String>?) -> [Main] {
        func newest(_ missing: Set<String>?) -> String? {
            missing.flatMap { missing in commits.first { !missing.contains($0.hash) }?.hash }
        }
        let (onMac, onServer) = (newest(mac), newest(server))
        if let onMac, onMac == onServer { return [Main(name: name, place: .both, hash: onMac)] }
        return [
            onMac.map { Main(name: name, place: .mac, hash: $0) },
            onServer.map { Main(name: name, place: .server, hash: $0) },
        ].compactMap(\.self)
    }
}
