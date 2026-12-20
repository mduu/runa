import DesignSystem
import RunaCore
import SwiftUI

/// The search in all folders: it takes the place of the tree (container).
public struct SearchSidebar: View {
    @Bindable private var model: SearchModel
    private let open: (SearchHit) -> Void
    @FocusState private var isFocused: Bool

    public init(model: SearchModel, open: @escaping (SearchHit) -> Void) {
        self.model = model
        self.open = open
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Search in all folders", text: $model.query)
                    .textFieldStyle(.roundedBorder)
                    .focused($isFocused)
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .help("Close the search (Esc)")
            }
            .padding(10)
            List {
                ForEach(model.results) { result in
                    Section {
                        ForEach(result.hits) { hit in
                            Button {
                                open(hit)
                            } label: {
                                Text(Self.marked(hit.text, query: model.query))
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text(verbatim: "\(result.document.root.lastPathComponent) › \(result.document.path)")
                            .lineLimit(1)
                            .truncationMode(.head)
                            .help(result.document.url.path)
                    }
                }
            }
            .listStyle(.sidebar)
            .overlay {
                if model.results.isEmpty, !model.isSearching, model.query.count >= 2 {
                    ContentUnavailableView.search(text: model.query)
                }
            }
        }
        .onAppear { isFocused = true }
    }

    private func close() {
        model.query = ""
        model.isPresented = false
    }

    static func marked(_ text: String, query: String) -> AttributedString {
        var result = AttributedString(text)
        let options: String.CompareOptions = [.caseInsensitive]
        if let range = result.range(of: query.trimmingCharacters(in: .whitespaces), options: options) {
            result[range].foregroundColor = RunaColor.brandPrimary
            result[range].font = .body.bold()
        }
        return result
    }
}
