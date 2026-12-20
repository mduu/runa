import DesignSystem
import FeatureClaude
import FeatureTerminal
import FeatureUpdates
import FeatureWorktrees
import SwiftUI

struct SettingsView: View {
    let worktrees: WorktreesModel
    @AppStorage(AppSettings.claudeModel) private var claudeModel = ClaudeModels.standard
    @AppStorage(AppSettings.claudeLanguage) private var claudeLanguage = ""
    @AppStorage(AppSettings.appearance) private var appearance = AppearanceSetting.auto
    @AppStorage(AppSettings.openInSource) private var openInSource = false
    @AppStorage(AppSettings.openLocked) private var openLocked = false
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.columnWidth) private var columnWidth = AppSettings.defaultColumnWidth
    @State private var defaultApp = DefaultApp()
    @AppStorage(UpdateModel.automaticKey) private var looksForUpdates = true
    @AppStorage(TerminalPreferences.fontSizeKey) private var terminalFontSize = TerminalPreferences.defaultFontSize
    @AppStorage(TerminalPreferences.leftOptionIsMetaKey) private var leftOptionIsMeta = false

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { pane { general } }
            Tab("Text", systemImage: "textformat") { pane { text } }
            Tab("Claude", systemImage: "sparkles") { pane { claude } }
            Tab("Worktrees", systemImage: "arrow.triangle.branch") { pane { worktreeList } }
            Tab("Terminal", systemImage: "terminal") { pane { terminal } }
        }
        .frame(width: 520, height: 420)
        .containerBackground(RunaColor.surfacePrimary, for: .window)
        .onChange(of: appearance) { _, value in value.apply() }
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
    }

    @ViewBuilder private var text: some View {
        LabeledContent("Size") { Stepper("\(Int(fontSize)) pt", value: $fontSize, in: AppSettings.fontSizes) }
        LabeledContent("Column width") {
            Stepper("\(Int(columnWidth)) pt", value: $columnWidth, in: 480...1200, step: 40)
        }
    }

    @ViewBuilder private var claude: some View {
        Picker("Model", selection: $claudeModel) {
            ForEach(ClaudeModels.all, id: \.self) { Text(verbatim: $0.capitalized).tag($0) }
        }
        Picker("Answers in", selection: $claudeLanguage) {
            Text("The language of the message").tag("")
            Text("English").tag("English")
            Text("German").tag("German")
        }
        Section {
            Text("Runa uses your local Claude Code with its own login. An order can change Markdown files only.")
                .foregroundStyle(.secondary)
        }
    }

    private var worktreeList: some View {
        Section("Made by Runa") {
            WorktreeRecordsView(records: worktrees.records, isWorking: worktrees.isWorking) {
                Task { await worktrees.cleanUp(isRequested: true) }
            }
        }
    }

    @ViewBuilder private var terminal: some View {
        LabeledContent("Size") {
            Stepper("\(Int(terminalFontSize)) pt", value: $terminalFontSize, in: TerminalPreferences.fontSizes)
        }
        Toggle("Use the left Option key as Meta", isOn: $leftOptionIsMeta)
    }
}

/// The version and the licences of the bundled open-source software.
struct AboutView: View {
    private static let components = ["swift-markdown-engine", "highlight.js", "Mermaid", "SwiftTerm"]
    @State private var selection = components[0]

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text(verbatim: "Runa").font(.title.weight(.semibold))
            Text("Version \(version)").foregroundStyle(.secondary)
            Picker("Open-source software", selection: $selection) {
                ForEach(Self.components, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            ScrollView {
                Text(verbatim: license).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 220)
        }
        .padding(24)
        .frame(width: 560)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private var license: String {
        Bundle.main.url(forResource: selection, withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}
