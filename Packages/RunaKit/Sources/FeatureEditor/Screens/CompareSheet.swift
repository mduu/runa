import DesignSystem
import RunaCore
import SwiftUI

/// The open document against the same file in a different worktree (container).
public struct CompareSheet: View {
    private let path: String
    private let text: String
    private let place: String
    private let other: URL
    private let otherPlace: String
    @Environment(\.dismiss) private var dismiss
    @State private var result: Result?

    private enum Result: Equatable, Sendable {
        case diff(String)
        case equal, unreadable
    }

    public init(path: String, text: String, place: String, other: URL, otherPlace: String) {
        self.path = path
        self.text = text
        self.place = place
        self.other = other
        self.otherPlace = otherPlace
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: path).font(.headline)
                    Text("− \(place), + \(otherPlace)").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
            Divider()
            Group {
                switch result {
                case .diff(let diff): DiffTextView(diff: diff)
                case .equal: ContentUnavailableView("The files are the same", systemImage: "equal")
                case .unreadable:
                    ContentUnavailableView("Runa cannot read the other file", systemImage: "exclamationmark.triangle")
                case nil: ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 680, minHeight: 440)
        .task {
            let (text, other) = (text, other)
            result = await Task.detached { Self.compare(text, with: other) }.value
        }
    }

    private nonisolated static func compare(_ text: String, with other: URL) -> Result {
        guard let data = try? Data(contentsOf: other), let file = TextFile(data) else { return .unreadable }
        let diff = LineDiff.text(from: text, to: file.text)
        return diff.isEmpty ? .equal : .diff(diff)
    }
}
