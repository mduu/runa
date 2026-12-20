import DesignSystem
import SwiftUI

/// The writing tools and their proposal, at the bottom of the document (container).
public struct ProposalPanel: View {
    private let model: ProposalModel
    private let modelName: String
    private let accept: () -> Void
    @State private var instruction = ""
    @FocusState private var isFocused: Bool

    public init(model: ProposalModel, modelName: String, accept: @escaping () -> Void) {
        self.model = model
        self.modelName = modelName
        self.accept = accept
    }

    public var body: some View {
        if let source = model.source {
            VStack(alignment: .leading, spacing: 10) {
                switch model.phase {
                case .choosing: chooser
                case .writing, .ready, .failed:
                    ProposalTextView(original: source.text, text: model.text, isWriting: model.phase == .writing)
                    if case .failed(let message) = model.phase {
                        Label(message, systemImage: "exclamationmark.triangle").lineLimit(3)
                    }
                    actions
                }
            }
            .padding(16)
            .floatingPanel()
            .padding(20)
            .frame(maxWidth: 760)
            .onExitCommand { model.dismiss() }
            .onAppear { isFocused = true }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 10) {
            field("What should Claude do with the text?") { model.start(.instruction($0), model: modelName) }
            HStack {
                ForEach(WritingTool.presets, id: \.self) { tool in
                    Button(tool.title) { model.start(tool, model: modelName) }
                }
            }
            .buttonStyle(ChipButtonStyle())
            .font(.callout)
            HStack {
                Text("\(model.source?.text.count ?? 0) characters").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { model.dismiss() }
            }
            .font(.callout)
        }
    }

    private var actions: some View {
        HStack {
            if model.phase == .ready {
                field("Refine…") { model.refine($0) }
            } else if model.phase == .writing {
                ProgressView().controlSize(.small)
                Text(model.tool?.title ?? "").foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button("Dismiss") { model.dismiss() }.keyboardShortcut(.cancelAction)
            Button("Try Again") { model.tryAgain() }.disabled(model.phase == .writing)
            Button("Accept", action: accept).keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent).disabled(model.phase != .ready).help("Accept (⌘⏎)")
        }
    }

    private func field(_ prompt: LocalizedStringKey, submit: @escaping (String) -> Void) -> some View {
        TextField(prompt, text: $instruction)
            .textFieldStyle(.plain)
            .padding(10)
            .focused($isFocused)
            .userField(isFocused: isFocused)
            .onSubmit {
                let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return }
                instruction = ""
                submit(text)
            }
    }
}

/// The text from before, struck through, and the new text with the AI accent (pure).
struct ProposalTextView: View {
    let original: String
    let text: String
    let isWriting: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: original.trimmingCharacters(in: .newlines))
                    .strikethrough().foregroundStyle(.secondary)
                Text(verbatim: text.isEmpty && isWriting ? "…" : text.trimmingCharacters(in: .newlines))
                    .textSelection(.enabled)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading).claudeCard()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 300)
        .fixedSize(horizontal: false, vertical: original.count + text.count < 900)
    }
}

#Preview {
    ProposalTextView(
        original: "Export writes the document as a file in the PDF format.", text: "Export writes a PDF.",
        isWriting: false
    ).padding().frame(width: 500)
}
