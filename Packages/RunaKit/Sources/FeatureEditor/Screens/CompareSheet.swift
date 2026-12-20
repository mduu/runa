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
    @State private var otherText: String?
    @State private var isUnreadable = false

    public init(path: String, text: String, place: String, other: URL, otherPlace: String) {
        self.path = path
        self.text = text
        self.place = place
        self.other = other
        self.otherPlace = otherPlace
    }

    public var body: some View {
        Group {
            if isUnreadable {
                ContentUnavailableView {
                    Label("Runa cannot read the other file", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            } else {
                ChangesScreen(
                    title: path, subtitle: String(localized: "From \(place) to \(otherPlace)"),
                    before: otherText == nil ? nil : text, after: otherText ?? "", appearance: EditorAppearance(),
                    close: { dismiss() })
            }
        }
        .frame(minWidth: 720, idealWidth: 860, minHeight: 480, idealHeight: 640)
        .task {
            let other = other
            otherText = await Task.detached { (try? Data(contentsOf: other)).flatMap(TextFile.init)?.text }.value
            isUnreadable = otherText == nil
        }
    }
}
