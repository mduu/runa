import SwiftUI

/// The settings of the terminal (the rows of a `Form`).
public struct TerminalSettingsView: View {
    @AppStorage(TerminalPreferences.shellKey) private var shell = ""
    @AppStorage(TerminalPreferences.externalTerminalKey) private var externalApp = ""
    @AppStorage(TerminalPreferences.fontSizeKey) private var fontSize = TerminalPreferences.defaultFontSize
    @AppStorage(TerminalPreferences.leftOptionIsMetaKey) private var leftOptionIsMeta = false
    @State private var usesCustomApp = false

    public init() {}

    public var body: some View {
        Group {
            TextField("Shell", text: $shell, prompt: Text(ShellLaunch.loginShell()))
                .help("Leave empty to use your login shell.")
            Stepper(value: $fontSize, in: TerminalPreferences.fontSizes, step: 1) {
                Text("Font size: \(Int(TerminalPreferences.fontSize(fontSize))) pt")
            }
            Toggle("Use the left Option key as Meta", isOn: $leftOptionIsMeta)
                .help(
                    "On: left ⌥B sends ESC b, as some shells and editors expect, and the right ⌥ types characters. "
                        + "Off: both ⌥ keys type what the keyboard layout puts on them, such as ~ @ [ ] on Swiss "
                        + "keyboards. With arrows, Backspace and Enter, ⌥ jumps words either way.")
            Picker("External terminal", selection: appSelection) {
                ForEach(ExternalTerminal.presets) { Text($0.name).tag($0.bundleIdentifier) }
                Text("Other…").tag(Self.other)
            }
            if usesCustomApp || !isPreset {
                TextField("Bundle identifier", text: $externalApp, prompt: Text(verbatim: "com.example.Terminal"))
            }
        }
    }

    private static let other = "other"

    private var isPreset: Bool {
        externalApp.isEmpty || ExternalTerminal.presets.contains { $0.bundleIdentifier == externalApp }
    }

    private var appSelection: Binding<String> {
        Binding(
            get: {
                if usesCustomApp || !isPreset { return Self.other }
                return externalApp.isEmpty ? ExternalTerminal.terminal.bundleIdentifier : externalApp
            },
            set: { value in
                usesCustomApp = value == Self.other
                if !usesCustomApp { externalApp = value }
            })
    }
}

#Preview {
    Form { TerminalSettingsView() }
        .formStyle(.grouped)
}
