import SwiftUI

/// The headings of the open document (pure).
public struct OutlineView: View {
    private let items: [OutlineItem]
    private let select: (OutlineItem) -> Void

    public init(items: [OutlineItem], select: @escaping (OutlineItem) -> Void) {
        self.items = items
        self.select = select
    }

    public var body: some View {
        if items.isEmpty {
            ContentUnavailableView("No headings", systemImage: "list.bullet.indent")
        } else {
            List(items) { item in
                Button {
                    select(item)
                } label: {
                    Text(item.title)
                        .lineLimit(2)
                        .fontWeight(item.level <= 2 ? .medium : .regular)
                        .foregroundStyle(item.level <= 2 ? .primary : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, CGFloat(item.level - 1) * 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    OutlineView(items: Outline.items(in: "# Title\n## One\n### Detail\n## Two"), select: { _ in })
        .frame(width: 260, height: 300)
}
