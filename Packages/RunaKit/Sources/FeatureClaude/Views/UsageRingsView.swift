import DesignSystem
import SwiftUI

/// What is left of the 5-hour window (outside) and of the week (pure).
public struct UsageRingsView: View {
    private let usage: ClaudeUsage

    public init(usage: ClaudeUsage) { self.usage = usage }

    public var body: some View {
        ZStack {
            ring(usage.fiveHour, inset: 1)
            ring(usage.week, inset: 5)
        }
        .frame(width: 20, height: 20)
        .help(Text(verbatim: description))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Claude usage")
        .accessibilityValue(Text(verbatim: description))
    }

    @ViewBuilder private func ring(_ window: ClaudeUsage.Window?, inset: CGFloat) -> some View {
        Circle().inset(by: inset).stroke(.quaternary, lineWidth: 2.5)
        if let left = window?.remaining() {
            Circle().inset(by: inset).trim(from: 0, to: max(left, 0.01))
                .stroke(
                    left <= 0.2 ? AnyShapeStyle(RunaColor.accentEmber) : AnyShapeStyle(AIAccent.prominentFill),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
    }

    private var description: String {
        [
            (String(localized: "5-hour window"), usage.fiveHour), (String(localized: "Week"), usage.week),
        ].map { name, window in
            guard let window else { return String(localized: "\(name): not reported yet") }
            let left = window.remaining().formatted(.percent.precision(.fractionLength(0)))
            guard let reset = window.resetsAt, reset > .now else { return String(localized: "\(name): \(left) left") }
            let time = reset.formatted(.relative(presentation: .named))
            return String(localized: "\(name): \(left) left, resets \(time)")
        }.joined(separator: "\n")
    }
}

#Preview {
    HStack {
        UsageRingsView(
            usage: ClaudeUsage(
                fiveHour: .init(utilization: 0.4, resetsAt: nil), week: .init(utilization: 0.85, resetsAt: nil)))
        UsageRingsView(usage: ClaudeUsage(week: .init(utilization: 0.2, resetsAt: nil)))
    }
    .padding()
}
