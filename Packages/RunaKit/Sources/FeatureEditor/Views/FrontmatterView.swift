import DesignSystem
import SwiftUI

/// YAML frontmatter as a quiet block, one line until it is expanded (pure).
struct FrontmatterView: View {
    let frontmatter: Frontmatter
    @State private var isExpanded = false

    var body: some View {
        Button {
            isExpanded.toggle()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                Text(verbatim: isExpanded ? frontmatter.content : frontmatter.summary)
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(isExpanded ? nil : 1)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RunaColor.brandTint.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Frontmatter. Edit it in Source mode.")
    }
}

#Preview {
    FrontmatterView(frontmatter: Frontmatter("---\nname: spec\ndescription: A spec\n---\n# Title")).padding()
}
