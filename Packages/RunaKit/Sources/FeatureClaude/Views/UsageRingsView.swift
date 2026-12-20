import DesignSystem
import SwiftUI

/// What is left of each limit, the outer ring first (pure). `nil`: not known, only the track shows.
struct UsageRingsView: View {
    let remaining: [Double?]
    var lineWidth: CGFloat = 2.8
    var gap: CGFloat = 1.2

    var body: some View {
        ZStack {
            ForEach(Array(remaining.enumerated()), id: \.offset) { index, value in
                let inset = CGFloat(index) * (lineWidth + gap) + lineWidth / 2
                Circle().inset(by: inset).stroke(RunaColor.brandPrimary.opacity(0.18), lineWidth: lineWidth)
                if let value {
                    Circle().inset(by: inset).trim(from: 0, to: max(value, 0.005))
                        .stroke(Self.style(for: value), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
        }
        .animation(.snappy, value: remaining)
    }

    static func style(for remaining: Double) -> AnyShapeStyle {
        switch ClaudeUsage.Level(remaining: remaining) {
        case .plenty: AnyShapeStyle(AIAccent.prominentFill)
        case .low: AnyShapeStyle(RunaColor.accentEmber)
        case .critical: AnyShapeStyle(RunaColor.gitDeleted)
        }
    }

    static func textColor(for remaining: Double) -> Color {
        switch ClaudeUsage.Level(remaining: remaining) {
        case .plenty: .primary
        case .low: RunaColor.accentEmber
        case .critical: RunaColor.gitDeleted
        }
    }
}

/// The limits of the Claude subscription as rings in the toolbar (container). A click shows the details.
public struct ClaudeUsageButton: View {
    private let model: ClaudeUsageModel
    @State private var showsDetails = false

    public init(model: ClaudeUsageModel) { self.model = model }

    public var body: some View {
        Button {
            showsDetails.toggle()
        } label: {
            // Always the same size: the toolbar must not move when the rings fill.
            UsageRingsView(remaining: rings).frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .help(summary)
        .accessibilityLabel("Claude usage")
        .accessibilityValue(summary)
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            UsageDetailsView(
                usage: model.usage, isRefreshing: model.isRefreshing, failure: model.failure,
                refresh: { Task { await model.refresh() } })
        }
        .onChange(of: showsDetails) { _, isShown in if isShown { Task { await model.refreshIfOlder(than: 120) } } }
        .task { await model.refreshIfOlder(than: 300) }
    }

    private var rings: [Double?] {
        guard let usage = model.usage else { return [nil, nil] }
        return [usage.fiveHour?.remaining(), usage.week?.remaining()] + [usage.fable?.remaining()].filter { $0 != nil }
    }

    private var summary: String {
        guard let usage = model.usage else { return String(localized: "Claude usage: not known yet") }
        return UsageRow.rows(of: usage).map { row in
            let left = row.window.remaining().formatted(.percent.precision(.fractionLength(0)))
            return String(localized: "\(row.title): \(left) left")
        }.joined(separator: " · ")
    }
}

struct UsageRow: Identifiable {
    /// The place of the ring, from the outside.
    let id: Int
    let title: String
    let window: ClaudeUsage.Window

    static func rows(of usage: ClaudeUsage) -> [UsageRow] {
        [
            usage.fiveHour.map { UsageRow(id: 0, title: String(localized: "5-hour limit"), window: $0) },
            usage.week.map { UsageRow(id: 1, title: String(localized: "Week, all models"), window: $0) },
            usage.fable.map { UsageRow(id: 2, title: String(localized: "Week, Fable"), window: $0) },
        ].compactMap(\.self)
    }
}

/// Each limit with what is left and when it resets (pure).
struct UsageDetailsView: View {
    let usage: ClaudeUsage?
    var isRefreshing = false
    var failure: String?
    let refresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Claude subscription").font(.headline)
                Spacer()
                if let usage {
                    Text("Updated \(usage.updatedAt, format: .relative(presentation: .named))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button(action: refresh) {
                    if isRefreshing { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.clockwise") }
                }
                .buttonStyle(.borderless).disabled(isRefreshing)
                .help("Ask Claude Code for the limits. This is a very small request to Haiku.")
            }
            if let usage {
                let rows = UsageRow.rows(of: usage)
                ForEach(rows) { row($0, of: max(2, (rows.last?.id ?? 0) + 1)) }
            }
            if let failure {
                Text(failure).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if usage == nil {
                Text("Not known yet.").font(.callout).foregroundStyle(.secondary)
            }
            Text("Claude Code reports these numbers. Work in other sessions shows after the next update.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 320)
    }

    private func row(_ row: UsageRow, of count: Int) -> some View {
        let left = row.window.remaining()
        return HStack(spacing: 10) {
            // Only the ring of this limit is filled.
            UsageRingsView(remaining: (0..<count).map { $0 == row.id ? left : nil }).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: row.title).font(.callout.weight(.semibold))
                Text(verbatim: reset(row.window)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(left, format: .percent.precision(.fractionLength(0)))
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(UsageRingsView.textColor(for: left))
        }
        .accessibilityElement(children: .combine)
    }

    private func reset(_ window: ClaudeUsage.Window) -> String {
        guard let date = window.resetsAt else { return String(localized: "Reset time not known") }
        if date <= .now { return String(localized: "Full again") }
        let time =
            Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        return String(localized: "Resets \(time), \(date.formatted(.relative(presentation: .numeric)))")
    }
}

#Preview {
    let later = Date.now.addingTimeInterval(6_000)
    VStack {
        UsageRingsView(remaining: [0.82, 0.17, 0.06]).frame(width: 26, height: 26)
        UsageDetailsView(
            usage: ClaudeUsage(
                fiveHour: .init(utilization: 0.4, resetsAt: later), week: .init(utilization: 0.83, resetsAt: later),
                fable: .init(utilization: 0.94, resetsAt: later)), refresh: {})
        UsageDetailsView(usage: nil, refresh: {})
    }
    .padding()
}
