import FeatureTerminal
import FeatureWorktrees
import SwiftUI

struct SettingsView: View {
    let worktrees: WorktreesModel
    @AppStorage(AppSettings.appearance) private var appearance = AppearanceSetting.auto
    @AppStorage(AppSettings.openInSource) private var openInSource = false
    @AppStorage(AppSettings.openLocked) private var openLocked = false
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.columnWidth) private var columnWidth = AppSettings.defaultColumnWidth
    @AppStorage(TerminalPreferences.fontSizeKey) private var terminalFontSize = TerminalPreferences.defaultFontSize
    @AppStorage(TerminalPreferences.leftOptionIsMetaKey) private var leftOptionIsMeta = false

    var body: some View {
        Form {
            Section("General") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearanceSetting.allCases) { Text($0.title).tag($0) }
                }
                Picker("Runa starts in", selection: $openInSource) {
                    Text("Live Preview").tag(false)
                    Text("Source").tag(true)
                }
                Toggle("Open documents locked", isOn: $openLocked)
            }
            Section("Text") {
                LabeledContent("Size") { Stepper("\(Int(fontSize)) pt", value: $fontSize, in: AppSettings.fontSizes) }
                LabeledContent("Column width") {
                    Stepper("\(Int(columnWidth)) pt", value: $columnWidth, in: 480...1200, step: 40)
                }
            }
            Section("Terminal") {
                LabeledContent("Size") {
                    Stepper("\(Int(terminalFontSize)) pt", value: $terminalFontSize, in: TerminalPreferences.fontSizes)
                }
                Toggle("Use the left Option key as Meta", isOn: $leftOptionIsMeta)
            }
            Section("Runa's Worktrees") {
                WorktreeRecordsView(records: worktrees.records, isWorking: worktrees.isWorking) {
                    Task { await worktrees.cleanUp(isRequested: true) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: appearance) { _, value in value.apply() }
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
