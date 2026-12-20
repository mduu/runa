import AppKit
import DesignSystem
import SwiftUI

/// Asks for the title and the description of a pull request, creates it and shows its link (container).
public struct PullRequestSheet: View {
    public struct Request: Identifiable, Equatable, Sendable {
        public let root: URL
        public let branch: String
        public let base: String
        /// The page of the repository.
        public let page: URL
        public var id: String { root.path + branch }

        public init(root: URL, branch: String, base: String, page: URL) {
            self.root = root
            self.branch = branch
            self.base = base
            self.page = page
        }
    }

    private let request: Request
    private let service: PullRequestService
    private let draft: ((String) async throws -> String)?
    private let found: (PullRequest) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var text = PullRequestText(title: "", body: "")
    @State private var isDraft = false
    @State private var work: Work? = .loading
    @State private var result: PullRequest?
    @State private var error: String?
    /// What Claude wrote, until the user edits it.
    @State private var drafted: PullRequestText?
    @State private var task: Task<Void, Never>?

    private enum Work { case loading, drafting, creating }

    /// `draft`: writes a title and a description, `nil` without Claude Code. `found`: the pull request exists now.
    public init(
        request: Request, service: PullRequestService, draft: ((String) async throws -> String)? = nil,
        found: @escaping (PullRequest) -> Void
    ) {
        self.request = request
        self.service = service
        self.draft = draft
        self.found = found
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let result {
                PullRequestDoneView(pullRequest: result) { dismiss() }
            } else {
                form
            }
        }
        .padding(20)
        .frame(width: 600)
        .task { await load() }
        .onDisappear { if work != .creating { task?.cancel() } }
    }

    @ViewBuilder private var form: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Create a Pull Request").font(.headline)
            Text("Others can look at your changes on **\(request.branch)** before they go to **\(request.base)**.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        HStack(alignment: .top) {
            TextField("Title", text: $text.title).textFieldStyle(.plain).padding(10).background { fieldLook }
            if draft != nil { draftButton }
        }
        TextEditor(text: $text.body).font(.body).scrollContentBackground(.hidden).padding(8).frame(height: 220)
            .background { fieldLook }
            .accessibilityLabel("Description")
        Toggle("Not ready for review (draft)", isOn: $isDraft)
        if let error { Text(error).foregroundStyle(RunaColor.accentEmber).textSelection(.enabled).lineLimit(5) }
        HStack {
            if isDraftByClaude { Text("Written by Claude").foregroundStyle(.secondary) }
            Spacer()
            if work != nil { StepRing(size: 16) }
            Button("Not Now", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).disabled(work == .creating)
            if service.isInstalled {
                Button("Create Pull Request", action: create).keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent).disabled(!canCreate)
            }
            if !service.isInstalled || error != nil {
                Button("Continue in the Browser", systemImage: "arrow.up.right", action: openPage).disabled(!canCreate)
            }
        }
        if !service.isInstalled {
            Text("With the GitHub CLI (`gh`), Runa can create the pull request here and show its link.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    /// The user's words have the user accent, a draft by Claude the AI accent until the first edit.
    @ViewBuilder private var fieldLook: some View {
        if isDraftByClaude { Color.clear.claudeCard(cornerRadius: 10) } else { Color.clear.userField(isFocused: false) }
    }

    private var isDraftByClaude: Bool { drafted != nil && drafted == text }

    private var canCreate: Bool {
        work == nil && !text.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder private var draftButton: some View {
        if work == .drafting {
            Button("Stop", systemImage: "stop.circle") { task?.cancel() }
        } else {
            Button("Draft", systemImage: "sparkles", action: writeDraft).disabled(work != nil)
                .help("Claude writes the title and the description from the changes")
        }
    }

    private func load() async {
        text = await service.start(for: request.branch, to: request.base, in: request.root)
        work = nil
    }

    private func writeDraft() {
        guard let draft else { return }
        let previous = text
        work = .drafting
        error = nil
        task = Task {
            defer { work = nil }
            do {
                let answer = try await draft(try await service.material(to: request.base, in: request.root))
                // What the user typed meanwhile stays.
                guard !Task.isCancelled, text == previous else { return }
                let new = PullRequestText(draft: answer)
                text = new
                drafted = new
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    private func create() {
        work = .creating
        error = nil
        task = Task {
            defer { work = nil }
            do {
                let pullRequest = try await service.create(
                    text, from: request.branch, to: request.base, isDraft: isDraft, in: request.root)
                found(pullRequest)
                result = pullRequest
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func openPage() {
        if let url = RemotePage.pullRequest(on: request.page, from: request.branch, to: request.base, text: text) {
            openURL(url)
            dismiss()
        }
    }
}

extension PullRequestText {
    /// The first line is the title, the rest the description.
    init(draft: String) {
        let parts = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        title = parts[0].trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        body = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }
}

/// The link of the new pull request (pure).
struct PullRequestDoneView: View {
    let pullRequest: PullRequest
    let close: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var didCopy = false

    var body: some View {
        Label {
            Text("The pull request \(pullRequest.number) is on GitHub").font(.headline)
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(RunaColor.gitAdded)
        }
        HStack {
            Text(verbatim: pullRequest.url.absoluteString).textSelection(.enabled).lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Button(didCopy ? "Copied" : "Copy Link", systemImage: didCopy ? "checkmark" : "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(pullRequest.url.absoluteString, forType: .string)
                didCopy = true
            }
        }
        .padding(10)
        .background(RunaColor.brandTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        HStack {
            Spacer()
            Button("Open on GitHub", systemImage: "arrow.up.right") { openURL(pullRequest.url) }
            Button("Done", action: close).keyboardShortcut(.defaultAction)
        }
    }
}

#Preview {
    if let url = URL(string: "https://github.com/example/harbor/pull/12") {
        VStack(alignment: .leading, spacing: 14) { PullRequestDoneView(pullRequest: PullRequest(url: url)) {} }
            .padding(20).frame(width: 600)
    }
}
