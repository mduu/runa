import AppKit
import FeatureEditor
import SwiftUI

/// Keys and defaults of the settings (`UserDefaults`).
enum AppSettings {
    static let appearance = "appearance"
    static let openInSource = "editor.openInSource"
    static let openLocked = "editor.openLocked"
    static let fontSize = "editor.fontSize"
    static let columnWidth = "editor.columnWidth"
    static let lastDocument = "window.lastDocument"
    static let claudeModel = "claude.model"
    static let writingModel = "claude.writingModel"
    static let claudeLanguage = "claude.language"
    static let changeTargets = "worktrees.changeTargets"
    static let mainBranchRules = "worktrees.mainBranchRules"
    static let refusingRepositories = "worktrees.refusingRepositories"
    static let autoFetch = "git.autoFetch"
    /// Off: Runa asks before it removes a finished worktree.
    static let tidyUp = "worktrees.tidyUp"
    static let pullRequests = "git.pullRequests"
    static let recentDocuments = "recentDocuments"

    static let defaultFontSize = 15.0
    static let defaultColumnWidth = 720.0
    static let fontSizes = 11.0...28.0
}

enum AppearanceSetting: String, CaseIterable, Identifiable {
    case auto, light, dark

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .auto: "Auto"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// Set on the app, so that AppKit text and the code colours follow too.
    func apply() {
        NSApp.appearance =
            switch self {
            case .auto: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
    }
}
