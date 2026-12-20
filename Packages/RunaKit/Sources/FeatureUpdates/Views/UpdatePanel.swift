import AppKit
import DesignSystem
import SwiftUI

/// The card of an update in the corner of the window (container).
public struct UpdatePanel: View {
    private let model: UpdateModel
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    public init(model: UpdateModel) { self.model = model }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            if model.isCardPresented {
                UpdateCardView(
                    state: model.state, currentVersion: model.currentVersion?.description ?? "",
                    canInstallInPlace: model.canInstallInPlace, install: { Task { await model.install() } },
                    later: model.later, skip: model.skip, openPage: { openURL($0) }
                )
                .padding(14)
                .transition(reducesMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.isCardPresented)
    }
}

/// A new version with its changes, then the download, the check and the restart (pure).
struct UpdateCardView: View {
    let state: UpdateModel.State
    let currentVersion: String
    let canInstallInPlace: Bool
    let install: () -> Void
    let later: () -> Void
    let skip: () -> Void
    let openPage: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.callout).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if case .available(let release) = state, !release.notes.isEmpty {
                Divider()
                ScrollView { MarkdownView(text: release.notes).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(maxHeight: 200).fixedSize(horizontal: false, vertical: true)
            }
            controls
        }
        .padding(16)
        .frame(width: 380)
        .floatingPanel()
    }

    private var title: String {
        switch state {
        case .idle, .checking: String(localized: "Runa looks for updates")
        case .upToDate: String(localized: "No update")
        case .available(let release): String(localized: "Runa \(release.version.description) is available")
        case .downloading(let release, _): String(localized: "Runa loads version \(release.version.description)")
        case .verifying: String(localized: "Runa checks the signature")
        case .relaunching: String(localized: "Runa restarts")
        case .downloaded(let release): String(localized: "Version \(release.version.description) is on your Mac")
        case .failed(nil, _): String(localized: "Runa cannot look for updates")
        case .failed(.some, _): String(localized: "The update is not installed")
        }
    }

    private var subtitle: String {
        switch state {
        case .idle, .checking: String(localized: "Runa asks GitHub for the latest release.")
        case .upToDate: String(localized: "GitHub has no version that is newer than \(currentVersion).")
        case .available(let release), .downloading(let release, _):
            sizeNote(release)
        case .verifying: String(localized: "Only a version that Apple notarized for the same developer can go in.")
        case .relaunching: String(localized: "The new version opens after this one closes.")
        case .downloaded:
            String(localized: "This Runa is not in the Applications folder. Drag the new version there.")
        case .failed(_, let message): message
        }
    }

    private func sizeNote(_ release: AppRelease) -> String {
        guard release.diskImageSize > 0 else { return String(localized: "You have \(currentVersion).") }
        let size = release.diskImageSize.formatted(.byteCount(style: .file))
        return String(localized: "You have \(currentVersion). The download has \(size).")
    }

    @ViewBuilder private var controls: some View {
        switch state {
        case .available:
            HStack {
                Button("Skip This Version", action: skip).buttonStyle(.borderless)
                Spacer()
                Button("Later", action: later)
                Button(canInstallInPlace ? "Install and Restart" : "Download", action: install)
                    .buttonStyle(.borderedProminent)
            }
        case .downloading(_, let progress): ProgressView(value: progress)
        case .idle, .checking, .verifying, .relaunching: ProgressView().progressViewStyle(.linear)
        case .upToDate, .downloaded:
            HStack {
                Spacer()
                Button("OK", action: later)
            }
        case .failed(let release, _):
            HStack {
                if let page = release?.page {
                    Button("Show on GitHub") { openPage(page) }.buttonStyle(.borderless)
                }
                Spacer()
                Button("Close", action: later)
                if release != nil { Button("Try Again", action: install).buttonStyle(.borderedProminent) }
            }
        }
    }
}

#Preview {
    let release = AppRelease(
        version: ReleaseVersion(parts: [0, 3, 0]), notes: "- Open paths from the terminal\n- Mark **changed** lines",
        diskImage: URL(filePath: "/dev/null"), diskImageSize: 9_000_000)
    let states: [UpdateModel.State] = [
        .available(release), .downloading(release, progress: 0.6), .verifying(release), .upToDate,
        .failed(release, "The network connection was lost."),
    ]
    ScrollView {
        ForEach(states.indices, id: \.self) { index in
            UpdateCardView(
                state: states[index], currentVersion: "0.2.0", canInstallInPlace: true, install: {}, later: {},
                skip: {}, openPage: { _ in }
            )
            .padding(8)
        }
    }
    .frame(height: 800)
}
