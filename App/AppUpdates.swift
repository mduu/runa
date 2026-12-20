import FeatureUpdates
import Foundation

extension UpdateModel {
    /// The releases of Runa on GitHub.
    static func live() -> UpdateModel {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return UpdateModel(
            fetcher: GitHubReleaseFetcher(), installer: SystemUpdateInstaller(),
            currentVersion: ReleaseVersion(version))
    }

    /// An example for screenshots (`--show update`). It has no file to load.
    static let sample = State.available(
        AppRelease(
            version: ReleaseVersion(parts: [9, 9, 9]),
            notes: "- A command-click opens paths from the terminal\n- A bar marks the lines that **Claude** changed",
            diskImage: URL(filePath: "/dev/null"), diskImageSize: 9_000_000))
}

extension AppModel {
    /// The answer shows in the main window.
    func checkForUpdates() {
        windows.main()
        Task { await updates.check(userInitiated: true) }
    }
}
