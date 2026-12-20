import SwiftUI

/// A message above a document with its actions. One at a time.
public struct BannerView<Actions: View>: View {
    private let symbol: String
    private let message: LocalizedStringKey
    private let actions: Actions

    public init(symbol: String, message: LocalizedStringKey, @ViewBuilder actions: () -> Actions) {
        self.symbol = symbol
        self.message = message
        self.actions = actions()
    }

    public var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(RunaColor.accentEmber)
            Text(message).lineLimit(2)
            Spacer(minLength: 12)
            actions
        }
        .font(.callout)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(RunaColor.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(RunaColor.accentEmber.opacity(0.7))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

/// Lines of a unified diff, coloured by their first character. The sign stays visible.
public struct DiffTextView: View {
    private let lines: [String]

    public init(diff: String) {
        lines = diff.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line.isEmpty ? " " : line)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(line.hasPrefix("@@") ? .secondary : .primary)
                            .padding(.horizontal, 8)
                            .frame(minWidth: proxy.size.width, alignment: .leading)
                            .background(background(line))
                    }
                }
                .textSelection(.enabled)
            }
        }
    }

    private func background(_ line: String) -> Color {
        if line.hasPrefix("+") { return RunaColor.diffAdded }
        if line.hasPrefix("-") { return RunaColor.diffRemoved }
        return .clear
    }
}

#Preview("Banner") {
    BannerView(symbol: "exclamationmark.triangle", message: "The file changed on disk while you edited it.") {
        Button("Keep Mine") {}
        Button("Take Theirs") {}
    }
    .frame(width: 600)
}

#Preview("Diff") {
    DiffTextView(diff: "@@ -1,2 +1,2 @@\n # Title\n-old line\n+new line").frame(width: 400, height: 200)
}
