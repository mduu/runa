import Foundation
import Observation
import RunaCore

/// The commits of the open file, and which changes the window shows.
@MainActor
@Observable
public final class HistoryModel {
    public enum Selection: Hashable, Sendable {
        /// What is not committed yet.
        case current
        case commit(FileCommit)
    }

    /// The two texts to compare. `after` is `nil` for the text in the editor.
    public struct Versions: Equatable, Sendable {
        public let before: String
        public let after: String?
    }

    public private(set) var commits: [FileCommit] = []
    /// What the server and the default branch have of them.
    public private(set) var marks = HistoryMarks()
    public private(set) var isLoading = false
    /// `nil`: the window shows the editor.
    public private(set) var selection: Selection?
    public private(set) var versions: Versions?
    /// The open file lies in a repository.
    public private(set) var isAvailable = false

    @ObservationIgnored private let service: GitService
    @ObservationIgnored private var document: DocumentID?
    /// The name in the last commit, if the file has a new one since then.
    @ObservationIgnored private var oldPath: String?
    /// The commits and the versions load on their own, so the newest request counts for each.
    @ObservationIgnored private var listRequest = 0
    @ObservationIgnored private var versionsRequest = 0

    public init(service: GitService = GitService()) { self.service = service }

    /// The window shows a different file.
    public func open(_ document: DocumentID?, isInRepository: Bool) {
        guard document != self.document || isInRepository != isAvailable else { return }
        self.document = document
        isAvailable = isInRepository
        commits = []
        marks = HistoryMarks()
        versions = nil
        listRequest += 1
        versionsRequest += 1
        // The changes stay on from file to file, a commit belongs to one file.
        if selection != .current || !isInRepository { selection = nil }
    }

    /// Reads the commits and the versions again, for example after a commit.
    public func refresh(oldPath: String? = nil) async {
        guard isAvailable, let document else { return }
        self.oldPath = oldPath
        listRequest += 1
        let request = listRequest
        isLoading = commits.isEmpty
        async let texts: Void = loadVersions()
        let list = (try? await service.history(of: document.path, in: document.root)) ?? []
        let marks = await service.marks(of: list, path: document.path, in: document.root)
        if request == listRequest {
            isLoading = false
            self.marks = marks
            commits = list
        }
        await texts
    }

    public func show(_ new: Selection?) async {
        guard isAvailable || new == nil else { return }
        selection = new
        await loadVersions()
    }

    private func loadVersions() async {
        versionsRequest += 1
        let request = versionsRequest
        let texts = await readVersions()
        if request == versionsRequest { versions = texts }
    }

    private func readVersions() async -> Versions? {
        guard let document, let selection else { return nil }
        switch selection {
        case .current:
            let path = "./" + (oldPath ?? document.path)
            return Versions(before: await service.text(of: path, at: "HEAD", in: document.root), after: nil)
        case .commit(let commit):
            let path = commit.oldPath ?? commit.path
            async let before = service.text(of: path, at: commit.hash + "^", in: document.root)
            async let after = service.text(of: commit.path, at: commit.hash, in: document.root)
            return Versions(before: await before, after: await after)
        }
    }
}
