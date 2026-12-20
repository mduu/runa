import DesignSystem
import RunaCore
import SwiftUI

/// Shows which files go to the main working copy, then brings them (container).
public struct BringSheet: View {
    private let plan: BringPlan
    private let isWorking: Bool
    private let bring: () -> Void
    @Environment(\.dismiss) private var dismiss

    public init(plan: BringPlan, isWorking: Bool, bring: @escaping () -> Void) {
        self.plan = plan
        self.isWorking = isWorking
        self.bring = bring
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            BringPlanView(plan: plan)
            HStack {
                if isWorking { ProgressView().controlSize(.small) }
                Spacer()
                if plan.problem == nil {
                    Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Bring to \(plan.target.displayName)", action: bring)
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(isWorking)
                } else {
                    Button("OK") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 500)
        .background(RunaColor.surfacePrimary)
    }
}

/// Pure.
struct BringPlanView: View {
    let plan: BringPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label(plan.source.displayName, systemImage: "arrow.triangle.branch").lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                Label(plan.target.displayName, systemImage: "house").layoutPriority(1)
            }
            .font(.headline)
            message.fixedSize(horizontal: false, vertical: true)
            switch plan.problem {
            case .changedThere(let files): list(files)
            case .conflict, nil: list(plan.files)
            case .nothingToBring: EmptyView()
            }
            if plan.problem == nil {
                if plan.commits > 0 {
                    Text("The commits of the worktree arrive as one change that is not committed.")
                        .foregroundStyle(.secondary)
                }
                Text("The worktree stays as it is.").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var message: Text {
        let target = plan.target.displayName
        switch plan.problem {
        case nil:
            return Text("These changes go to \(target). You look at them there and commit them yourself.")
        case .nothingToBring where plan.alreadyThere.isEmpty: return Text("This worktree has no changes.")
        case .nothingToBring: return Text("\(target) has all changes of this worktree already.")
        case .changedThere:
            return Text("These files have other changes in \(target). Commit them there first. Runa changed nothing.")
        case .conflict:
            let advice = String(localized: "Push the branch, and merge it with a pull request or in the terminal.")
            return Text("\(target) has different text in the same places. Runa changed nothing. \(advice)")
        }
    }

    private func list(_ files: [String]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(files, id: \.self) { file in
                    Label {
                        Text(verbatim: file).lineLimit(1).truncationMode(.head)
                    } icon: {
                        Image(systemName: plan.newFiles.contains(file) ? "doc.badge.plus" : "doc.text")
                            .foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .frame(height: min(170, CGFloat(files.count) * 21 + 20))
        .background(RunaColor.brandTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

#Preview {
    let trees = [("runa/export", false), ("main", true)].map {
        Worktree(url: URL(fileURLWithPath: "/" + $0.0), branch: $0.0, head: "1", isMain: $0.1)
    }
    let problems: [BringPlan.Problem?] = [nil, .conflict, .changedThere(["specs/export.md"])]
    return VStack(spacing: 20) {
        ForEach(problems.indices, id: \.self) { index in
            BringSheet(
                plan: BringPlan(
                    source: trees[0], target: trees[1], files: ["specs/export.md", "specs/new.md"], alreadyThere: [],
                    commits: 2, problem: problems[index], newFiles: ["specs/new.md"], mergedFiles: []),
                isWorking: false, bring: {})
        }
    }
}
