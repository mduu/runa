import AppKit
import DesignSystem
import SwiftUI

/// The commits of the open file on a line of time (container).
public struct HistoryPanel: View {
    private let model: HistoryModel

    public init(model: HistoryModel) { self.model = model }

    public var body: some View {
        if model.commits.isEmpty, !model.isLoading {
            ContentUnavailableView(
                "No commits yet", systemImage: "clock.arrow.circlepath",
                description: Text("The history starts with the first commit of this file."))
        } else {
            HistoryView(commits: model.commits, marks: model.marks, selection: model.selection) { new in
                Task { await model.show(new == model.selection ? nil : new) }
            }
        }
    }
}

/// Pure.
struct HistoryView: View {
    let commits: [FileCommit]
    let marks: HistoryMarks
    let selection: HistoryModel.Selection?
    let select: (HistoryModel.Selection) -> Void

    private struct Day: Identifiable {
        let id: Date
        var commits: [FileCommit]
    }

    private var days: [Day] {
        commits.reduce(into: []) { days, commit in
            let day = Calendar.current.startOfDay(for: commit.date)
            if days.last?.id == day {
                days[days.count - 1].commits.append(commit)
            } else {
                days.append(Day(id: day, commits: [commit]))
            }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                currentRow
                if marks.newerInMain > 0 { newerRow }
                ForEach(days) { day in
                    Text(verbatim: title(of: day.id)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.leading, 42).padding(.top, 12).padding(.bottom, 2)
                    ForEach(day.commits) { commit in
                        CommitRow(
                            commit: commit, isPushed: marks.unpushed.map { !$0.contains(commit.hash) },
                            main: marks.main.filter { $0.hash == commit.hash },
                            isSelected: selection == .commit(commit),
                            select: { select(.commit(commit)) })
                    }
                }
            }
            .padding(10)
            .background(alignment: .topLeading) {
                // The line of time runs behind the marks.
                Rectangle().fill(RunaColor.hairline).frame(width: 2).padding(.leading, 28).padding(.vertical, 30)
            }
        }
    }

    private var currentRow: some View {
        HistoryRow(
            isSelected: selection == .current, select: { select(.current) },
            mark: {
                Image(systemName: "pencil.line").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 26, height: 26).background(UserAccent.prominentFill, in: Circle())
            },
            content: {
                let ink = RowInk(isSelected: selection == .current)
                Text("Current Changes").font(.callout.weight(.medium)).foregroundStyle(ink.primary)
                Text("since the last commit").font(.caption).foregroundStyle(ink.secondary)
            }
        )
        .help("Show what is not committed yet (⌥⌘D)")
    }

    private var newerRow: some View {
        Label(
            marks.newerInMain == 1
                ? "\(marks.mainName) has 1 newer commit of this file"
                : "\(marks.mainName) has \(marks.newerInMain) newer commits of this file",
            systemImage: "house"
        )
        .font(.caption).foregroundStyle(RunaColor.brandPrimary)
        .padding(.leading, 42).padding(.top, 4)
        .help("These commits are not in the branch that you read now")
    }

    private func title(of day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return String(localized: "Today") }
        if Calendar.current.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(date: .abbreviated, time: .omitted)
    }
}

private struct CommitRow: View {
    let commit: FileCommit
    /// `nil`: the repository has no server.
    let isPushed: Bool?
    /// Set when the default branch stands here.
    let main: [HistoryMarks.Main]
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        HistoryRow(
            isSelected: isSelected, select: select,
            mark: {
                AuthorBadge(name: commit.author)
            },
            content: {
                Text(verbatim: commit.subject).font(.callout).lineLimit(3).foregroundStyle(ink.primary)
                HStack(spacing: 6) {
                    Text(verbatim: commit.author).lineLimit(1)
                    Text(commit.date, format: .dateTime.hour().minute()).layoutPriority(1)
                    if isPushed == true {
                        Image(systemName: "checkmark.icloud").foregroundStyle(ink.color(RunaColor.gitAdded))
                            .accessibilityLabel("Pushed")
                            .help("Pushed: the server has this commit")
                    }
                    Spacer(minLength: 4)
                    if let added = commit.added, added > 0 {
                        Text(verbatim: "+\(added)").foregroundStyle(ink.color(RunaColor.gitAdded))
                    }
                    if let removed = commit.removed, removed > 0 {
                        Text(verbatim: "−\(removed)").foregroundStyle(ink.color(RunaColor.gitDeleted))
                    }
                }
                .font(.caption.monospacedDigit()).foregroundStyle(ink.secondary)
                if isPushed == false || !main.isEmpty { chips }
                if let old = commit.oldPath {
                    Text("Renamed from \(old)").font(.caption).foregroundStyle(ink.secondary).lineLimit(1)
                        .truncationMode(.head)
                }
            }
        )
        .help(Text(verbatim: commit.shortHash + " · " + commit.date.formatted(date: .long, time: .shortened)))
        .contextMenu {
            Button("Copy Commit Hash") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(commit.hash, forType: .string)
            }
        }
    }
}

extension CommitRow {
    fileprivate var ink: RowInk { RowInk(isSelected: isSelected) }

    private var chips: some View {
        HStack(spacing: 4) {
            ForEach(main) { mark in
                chip(mark.title, symbol: "house.fill", color: RunaColor.brandPrimary)
                    .help("\(mark.name) has this commit and all commits below it")
            }
            if isPushed == false {
                chip("Not pushed", symbol: "arrow.up", color: RunaColor.accentEmber)
                    .help("This commit is only on this Mac. Push it, so that others can see it.")
            }
        }
        .padding(.top, 2)
    }

    private func chip(_ title: LocalizedStringKey, symbol: String, color: Color) -> some View {
        let color = ink.color(color)
        return HStack(spacing: 4) {
            Image(systemName: symbol).imageScale(.small)
            Text(title).lineLimit(1)
        }
        .font(.caption.weight(.medium)).foregroundStyle(color)
        .padding(.horizontal, 7).padding(.vertical, 2)
        // On the selection fill, a light fill would take the contrast of the text.
        .background(isSelected ? .clear : color.opacity(0.14), in: Capsule())
        .overlay { if isSelected { Capsule().strokeBorder(color.opacity(0.6)) } }
    }
}

extension HistoryMarks.Main {
    fileprivate var title: LocalizedStringKey {
        switch place {
        case .both: "\(name)"
        case .mac: "\(name) on this Mac"
        case .server: "\(name) on the server"
        }
    }
}

private struct HistoryRow<Mark: View, Content: View>: View {
    let isSelected: Bool
    let select: () -> Void
    @ViewBuilder let mark: Mark
    @ViewBuilder let content: Content
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(alignment: .top, spacing: 10) {
                mark
                VStack(alignment: .leading, spacing: 2) { content }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(6)
            .background(
                isSelected ? RunaColor.selectionFill : RunaColor.brandPrimary.opacity(isHovered ? 0.08 : 0),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The text colours of a row: on the selection fill, every colour becomes light, so that it stays readable.
private struct RowInk {
    let isSelected: Bool

    var primary: AnyShapeStyle { isSelected ? AnyShapeStyle(RunaColor.selectionText) : AnyShapeStyle(.primary) }
    var secondary: AnyShapeStyle { isSelected ? AnyShapeStyle(RunaColor.selectionDetail) : AnyShapeStyle(.secondary) }
    func color(_ color: Color) -> Color { isSelected ? RunaColor.selectionDetail : color }
}

/// The initials of an author. The same name always has the same colour.
private struct AuthorBadge: View {
    let name: String

    var body: some View {
        Text(verbatim: initials).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white)
            .frame(width: 26, height: 26)
            .background(Color(hue: hue, saturation: 0.55, brightness: 0.52).gradient, in: Circle())
            .accessibilityHidden(true)
    }

    private var initials: String {
        let words = name.split(separator: " ")
        return [words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first }.map { String($0) }.joined()
            .uppercased()
    }

    private var hue: Double {
        let sum = name.unicodeScalars.reduce(UInt32(2_166_136_261)) { ($0 ^ $1.value) &* 16_777_619 }
        // The golden ratio spreads the colours.
        return (Double(sum % 1_000) * 0.618_034).truncatingRemainder(dividingBy: 1)
    }
}

#Preview {
    let commits = [
        FileCommit(
            hash: "a1b2c3d4", author: "Ada Byron", date: .now, subject: "Explain the export", added: 12, removed: 3,
            path: "a.md", oldPath: nil),
        FileCommit(
            hash: "b1b2c3d4", author: "Alan Turing", date: .now.addingTimeInterval(-90_000),
            subject: "Rename the spec", added: 0, removed: 0, path: "a.md", oldPath: "old.md"),
    ]
    var marks = HistoryMarks()
    marks.unpushed = ["a1b2c3d4"]
    marks.main = HistoryMarks.main("main", in: commits, mac: [], server: ["a1b2c3d4"])
    return HistoryView(commits: commits, marks: marks, selection: .commit(commits[0])) { _ in }.frame(
        width: 300, height: 400)
}
