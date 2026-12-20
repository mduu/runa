/// What the user decided for the orders of one repository.
public enum ChangeTargetPreference: String, Codable, Sendable, CaseIterable {
    case ask, alwaysWorktree, alwaysHere
}

/// Everything the decision depends on (specs/architecture.md §10.3).
public struct ChangeSituation: Equatable, Sendable {
    public enum Origin: Sendable { case typing, writingTool, order }

    public enum Place: Sendable {
        case plainFolder
        case linkedWorktree
        case defaultBranch
        case featureBranch
        /// The main working copy without a branch.
        case detached
    }

    public var origin: Origin
    public var place: Place
    /// The change stays inside the open document.
    public var touchesOnlyOpenDocument: Bool
    /// A terminal tab or an order of Runa's runs in this working copy.
    public var hasSession: Bool
    /// The files of the change have uncommitted changes. A new worktree would not have them.
    public var concernedFilesChanged: Bool
    public var otherFilesChanged: Bool
    public var preference: ChangeTargetPreference
    /// The default branch takes no direct changes.
    public var isProtected: Bool

    public init(
        origin: Origin, place: Place, touchesOnlyOpenDocument: Bool = false, hasSession: Bool = false,
        concernedFilesChanged: Bool = false, otherFilesChanged: Bool = false,
        preference: ChangeTargetPreference = .ask, isProtected: Bool = false
    ) {
        self.origin = origin
        self.place = place
        self.touchesOnlyOpenDocument = touchesOnlyOpenDocument
        self.hasSession = hasSession
        self.concernedFilesChanged = concernedFilesChanged
        self.otherFilesChanged = otherFilesChanged
        self.preference = preference
        self.isProtected = isProtected
    }
}

public enum ChangeTarget: Equatable, Sendable {
    public enum Doubt: Sendable { case session, concernedFiles, otherFiles, detached }

    case here
    case newWorktree
    case ask(Doubt)
}

/// Decides where a change goes. Pure, and tested as a table.
public enum ChangeTargetPolicy {
    public static func decide(_ situation: ChangeSituation) -> ChangeTarget {
        // A commit on a protected branch has no way to the server. A proposal goes there when the document is saved.
        if situation.isProtected, situation.place == .defaultBranch, situation.origin != .writingTool {
            guard situation.concernedFilesChanged else { return .newWorktree }
            // A new worktree does not have the open changes of the file.
            return situation.origin == .order ? .ask(.concernedFiles) : .here
        }
        guard situation.origin == .order, situation.place != .plainFolder else { return .here }
        switch situation.preference {
        case .alwaysWorktree: return .newWorktree
        case .alwaysHere: return situation.hasSession ? .ask(.session) : .here
        case .ask: break
        }
        return byPlace(situation)
    }

    /// The table, for a repository without a setting of its own.
    private static func byPlace(_ situation: ChangeSituation) -> ChangeTarget {
        if situation.place == .linkedWorktree { return situation.hasSession ? .ask(.session) : .here }
        if situation.concernedFilesChanged { return .ask(.concernedFiles) }
        if situation.hasSession { return .newWorktree }
        switch situation.place {
        case .defaultBranch: return situation.touchesOnlyOpenDocument ? .here : .newWorktree
        case .featureBranch: return situation.otherFilesChanged ? .ask(.otherFiles) : .here
        case .detached: return .ask(.detached)
        case .plainFolder, .linkedWorktree: return .here
        }
    }
}
