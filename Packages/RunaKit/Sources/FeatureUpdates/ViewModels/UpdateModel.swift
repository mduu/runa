import Foundation
import OSLog
import Observation
import Platform

/// Finds new Runa releases on GitHub and installs them on a click (adapted from Sylvra and Mina).
@MainActor
@Observable
public final class UpdateModel {
    public enum State: Equatable {
        case idle
        case checking
        /// Shown after *Check for Updates…* only.
        case upToDate
        case available(AppRelease)
        case downloading(AppRelease, progress: Double)
        case verifying(AppRelease)
        /// Ready: Runa quits and opens the new version.
        case relaunching(AppRelease)
        /// Can't replace the app in place: the disk image is shown in the Finder.
        case downloaded(AppRelease)
        case failed(AppRelease?, String)
    }

    public private(set) var state: State = .idle
    /// The update card is shown (a found update keeps a toolbar button when the card is closed with *Later*).
    public var isCardPresented = false
    public let currentVersion: ReleaseVersion?

    /// The release that is waiting (shown as a toolbar button after *Later*).
    public var pendingRelease: AppRelease? {
        switch state {
        case .available(let release), .downloading(let release, _), .verifying(let release),
            .relaunching(let release), .downloaded(let release):
            release
        case .failed(let release, _): release
        case .idle, .checking, .upToDate: nil
        }
    }

    public var isWorking: Bool {
        switch state {
        case .checking, .downloading, .verifying, .relaunching: true
        default: false
        }
    }

    public var automaticallyChecks: Bool {
        get { defaults?.object(forKey: Self.automaticKey) as? Bool ?? true }
        set { defaults?.set(newValue, forKey: Self.automaticKey) }
    }

    public var canInstallInPlace: Bool { installer.canReplaceApp }

    public static let automaticKey = "updates.automaticChecks"
    static let lastCheckKey = "updates.lastCheck"
    static let skippedKey = "updates.skippedVersion"
    /// Time between automatic checks while Runa runs: once a day, also over several launches.
    public static let checkInterval: Duration = .seconds(24 * 3600)

    private let fetcher: any ReleaseFetching
    private let installer: any UpdateInstalling
    private let defaults: UserDefaults?
    private var checking: Task<Void, Never>?
    @ObservationIgnored private var lastCheckInMemory: Date?
    /// Saves every document. `false`: a text is still not on disk, so Runa must not restart.
    @ObservationIgnored public var saveAll: () async -> Bool = { true }
    private static let logger = RunaLog.logger("updates")

    /// - Parameters:
    ///   - currentVersion: the running version (`CFBundleShortVersionString`).
    ///   - defaults: stores the setting and a skipped version (`nil` in tests).
    public init(
        fetcher: any ReleaseFetching, installer: any UpdateInstalling, currentVersion: ReleaseVersion?,
        defaults: UserDefaults? = .standard
    ) {
        self.fetcher = fetcher
        self.installer = installer
        self.currentVersion = currentVersion
        self.defaults = defaults
    }

    // MARK: Checking

    /// Starts `keepChecking()` once; later calls (a reopened window) do nothing.
    public func startAutomaticChecks() {
        guard checking == nil else { return }
        checking = Task { [weak self] in await self?.keepChecking() }
    }

    /// At launch and every `checkInterval` while automatic checks are on.
    public func keepChecking() async {
        while !Task.isCancelled {
            let wait = timeToNextCheck
            if wait > 0 {
                try? await Task.sleep(for: .seconds(wait))
                continue
            }
            // Noted before the answer: a Mac without network must not ask all the time.
            lastCheck = .now
            if automaticallyChecks { await check(userInitiated: false) }
        }
    }

    /// Runa starts often as the app for Markdown files, so a new launch does not mean a new check.
    private var timeToNextCheck: TimeInterval {
        guard let lastCheck else { return 0 }
        let age = Date.now.timeIntervalSince(lastCheck)
        // A date in the future comes from a wrong clock.
        return age < 0 ? 0 : max(0, TimeInterval(Self.checkInterval.components.seconds) - age)
    }

    private var lastCheck: Date? {
        get { defaults?.object(forKey: Self.lastCheckKey) as? Date ?? lastCheckInMemory }
        set {
            lastCheckInMemory = newValue
            defaults?.set(newValue, forKey: Self.lastCheckKey)
        }
    }

    /// Looks for a newer release. Automatic checks stay silent unless one is found (and not skipped);
    /// *Check for Updates…* always answers, also when a skipped version is the newest.
    public func check(userInitiated: Bool) async {
        guard !isWorking else { return }
        if userInitiated {
            state = .checking
            isCardPresented = true
        }
        do {
            guard let release = try await fetcher.latestRelease(), let current = currentVersion,
                release.version > current
            else {
                if userInitiated { state = .upToDate } else if case .checking = state { state = .idle }
                return
            }
            if !userInitiated, release.version.description == skippedVersion {
                if case .checking = state { state = .idle }
                return
            }
            // A release already shown stays as it is (no card popping up again every few hours).
            if !userInitiated, pendingRelease == release { return }
            state = .available(release)
            isCardPresented = true
        } catch {
            Self.logger.error("Checking for updates failed: \(String(describing: error), privacy: .public)")
            if userInitiated { state = .failed(nil, error.localizedDescription) }
        }
    }

    private var isBusyInstalling: Bool {
        switch state {
        case .downloading, .verifying, .relaunching: true
        default: false
        }
    }

    // MARK: Actions

    /// Downloads, verifies and relaunches into the new version (or shows the disk image when the app can't be
    /// replaced where it is).
    public func install() async {
        guard let release = pendingRelease, !isBusyInstalling else { return }
        guard await saveAll() else {
            state = .failed(release, UpdateError.unsavedText.localizedDescription)
            return
        }
        state = .downloading(release, progress: 0)
        do {
            let image = try await installer.download(release) { [weak self] fraction in
                Task { @MainActor in self?.reportProgress(fraction, for: release) }
            }
            guard installer.canReplaceApp else {
                state = .downloaded(release)
                installer.reveal(diskImage: image)
                return
            }
            state = .verifying(release)
            let prepared = try await installer.prepare(diskImage: image)
            state = .relaunching(release)
            // A moment to read "Restarting…", then the swap.
            try? await Task.sleep(for: .milliseconds(600))
            do {
                // The user can type while the update loads.
                guard await saveAll() else { throw UpdateError.unsavedText }
                try installer.relaunch(with: prepared)
            } catch {
                installer.discard(prepared)
                throw error
            }
        } catch {
            Self.logger.error(
                "Installing \(release.version.description, privacy: .public) failed: \(String(describing: error), privacy: .public)"
            )
            state = .failed(release, error.localizedDescription)
        }
    }

    private func reportProgress(_ fraction: Double, for release: AppRelease) {
        guard case .downloading(let current, let old) = state, current == release, fraction > old else { return }
        state = .downloading(release, progress: fraction)
    }

    /// Closes the card; the toolbar keeps a button for the update.
    public func later() {
        isCardPresented = false
        if case .upToDate = state { state = .idle }
        if case .failed(nil, _) = state { state = .idle }
    }

    /// No more reminders for this version (a newer one is announced again).
    public func skip() {
        if let release = pendingRelease { defaults?.set(release.version.description, forKey: Self.skippedKey) }
        isCardPresented = false
        state = .idle
    }

    /// Shows a state without a look on GitHub, for screenshots.
    public func present(_ state: State) {
        self.state = state
        isCardPresented = true
    }

    private var skippedVersion: String? { defaults?.string(forKey: Self.skippedKey) }
}
