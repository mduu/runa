import DesignSystem
import SwiftUI

/// Find and replace for the live preview. The engine searches its own text.
struct FindBar: View {
    let isEditable: Bool
    let close: () -> Void
    @State private var query = ""
    @State private var replacement = ""
    @State private var count = 0
    @State private var index = 0
    @FocusState private var isFocused: Bool

    private var hasMatches: Bool { count >= 1 }

    var body: some View {
        HStack(spacing: 8) {
            TextField("Find", text: $query)
                .focused($isFocused)
                .onSubmit { step(1) }
                .frame(maxWidth: 220)
            Text(!hasMatches ? "0" : "\(index + 1) / \(count)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Button {
                step(-1)
            } label: {
                Image(systemName: "chevron.up")
            }.help("Previous")
            Button {
                step(1)
            } label: {
                Image(systemName: "chevron.down")
            }.help("Next")
            if isEditable {
                TextField("Replace", text: $replacement).frame(maxWidth: 180)
                Button("Replace") { replace(EditorServices.bus.replaceCurrent) }.disabled(!hasMatches)
                Button("All") { replace(EditorServices.bus.replaceAll) }.disabled(!hasMatches)
            }
            Spacer()
            Button("Done", action: close).keyboardShortcut(.cancelAction)
        }
        .textFieldStyle(.roundedBorder)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(RunaColor.surfaceSidebar)
        .onAppear { isFocused = true }
        .onDisappear { EditorServices.post(EditorServices.bus.findClearHighlights) }
        .onChange(of: query) {
            index = 0
            search()
        }
        .onReceive(NotificationCenter.default.publisher(for: EditorServices.bus.findResults ?? .init(""))) { note in
            count = note.userInfo?["count"] as? Int ?? 0
            index = min(index, max(0, count - 1))
        }
    }

    private func step(_ offset: Int) {
        guard hasMatches else { return }
        index = (index + offset + count) % count
        search()
    }

    private func search() {
        if query.isEmpty {
            count = 0
            EditorServices.post(EditorServices.bus.findClearHighlights)
        } else {
            EditorServices.post(EditorServices.bus.findQuery, ["query": query, "currentIndex": index])
        }
    }

    private func replace(_ name: Notification.Name?) {
        EditorServices.post(name, ["query": query, "replacement": replacement, "currentIndex": index])
    }
}
