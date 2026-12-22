import DesignSystem
import FeatureClaude
import FeatureTerminal
import FeatureUpdates
import FeatureWorktrees
import SwiftUI

struct SettingsView: View {
    let worktrees: WorktreesModel
    /// The setting for the servers changed.
    let updateAutoFetch: () -> Void
    @AppStorage(AppSettings.claudeModel) private var claudeModel = ClaudeModels.standard
    @AppStorage(AppSettings.writingModel) private var writingModel = ClaudeModels.writing
    @AppStorage(AppSettings.claudeLanguage) private var claudeLanguage = ""
    @AppStorage(AppSettings.appearance) private var appearance = AppearanceSetting.auto
    @AppStorage(AppSettings.openInSource) private var openInSource = false
    @AppStorage(AppSettings.openLocked) private var openLocked = false
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.columnWidth) private var columnWidth = AppSettings.defaultColumnWidth
    @State private var defaultApp = DefaultApp()
    @AppStorage(UpdateModel.automaticKey) private var looksForUpdates = true
    @AppStorage(AppSettings.autoFetch) private var fetchesByItself = true
    @AppStorage(AppSettings.tidyUp) private var tidiesUp = false
    @AppStorage(TerminalPreferences.settingsTabKey) private var tab = "general"

    var body: some View {
        TabView(selection: $tab) {
            Tab("General", systemImage: "gearshape", value: "general") { pane { general } }
            Tab("Text", systemImage: "textformat", value: "text") { pane { text } }
            Tab("Claude", systemImage: "sparkles", value: "claude") { pane { claude } }
            Tab("Worktrees", systemImage: "arrow.triangle.branch", value: "worktrees") { pane { worktreeList } }
            Tab("Terminal", systemImage: "terminal", value: TerminalPreferences.settingsTab) {
                pane { TerminalSettingsView() }
            }
        }
        .frame(width: 520, height: 420)
        .containerBackground(RunaColor.surfacePrimary, for: .window)
        .onChange(of: appearance) { _, value in value.apply() }
        .onChange(of: fetchesByItself) { updateAutoFetch() }
    }

    private func pane(@ViewBuilder _ content: () -> some View) -> some View {
        Form { content() }.formStyle(.grouped).scrollContentBackground(.hidden)
    }

    @ViewBuilder private var general: some View {
        Picker("Appearance", selection: $appearance) {
            ForEach(AppearanceSetting.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        Picker("Runa starts in", selection: $openInSource) {
            Text("Live Preview").tag(false)
            Text("Source").tag(true)
        }
        Toggle("Open documents locked", isOn: $openLocked)
        Section {
            LabeledContent("Markdown files open with") {
                if defaultApp.isRuna {
                    Label("Runa", systemImage: "checkmark.circle.fill")
                } else {
                    Button("Use Runa") { Task { await defaultApp.makeRunaDefault() } }
                }
            }
            if let message = defaultApp.errorMessage { Text(message).foregroundStyle(.secondary) }
        } footer: {
            if !defaultApp.isRuna, let name = defaultApp.currentName { Text("Now they open with \(name).") }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            defaultApp.refresh()
        }
        Section {
            Toggle("Look for updates once a day", isOn: $looksForUpdates)
        }
        Section {
            Toggle("Look for new commits on the servers", isOn: $fetchesByItself)
        } footer: {
            Text("At the start and every 15 minutes while you use Runa. You pull and push yourself.")
        }
    }

    @ViewBuilder private var text: some View {
        LabeledContent("Size") { Stepper("\(Int(fontSize)) pt", value: $fontSize, in: AppSettings.fontSizes) }
        LabeledContent("Column width") {
            Stepper("\(Int(columnWidth)) pt", value: $columnWidth, in: 480...1200, step: 40)
        }
    }

    @ViewBuilder private var claude: some View {
        Picker("Model for the chat", selection: $claudeModel) { models }
        Picker("Model to rewrite text and for commit messages", selection: $writingModel) { models }
        Picker("Answers in", selection: $claudeLanguage) {
            Text("The language of the message").tag("")
            Text("English").tag("English")
            Text("German").tag("German")
        }
        Section {
            Text("Runa uses your local Claude Code with its own login. It can change Markdown files only.")
                .foregroundStyle(.secondary)
        }
        if let installer = AppModel.skillInstaller { SkillSection(installer: installer) }
    }

    private var models: some View {
        ForEach(ClaudeModels.all, id: \.self) { Text(verbatim: $0.capitalized).tag($0) }
    }

    @ViewBuilder private var worktreeList: some View {
        Section {
            Toggle("Tidy up by itself", isOn: $tidiesUp)
                .onChange(of: tidiesUp) { _, isOn in
                    if isOn { Task { await worktrees.findFinished(isRequested: true) } }
                }
            Text(
                """
                Runa removes its finished worktrees, and local branches that are merged and gone on the server. \
                Nothing is lost. Off: Runa asks first.
                """
            )
            .font(.callout).foregroundStyle(.secondary)
        }
        Section("Made by Runa") {
            WorktreeRecordsView(
                records: worktrees.records, finished: worktrees.finished, isWorking: worktrees.isWorking,
                look: { Task { await worktrees.findFinished(isRequested: true, includesKept: true) } },
                remove: { Task { await worktrees.removeFinished(worktrees.finished) } })
        }
    }
}
