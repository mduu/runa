import SwiftUI

/// The AI accent, violet to teal: only for what Claude wrote (specs/ux.md §3.1). The same colours as in Sylvra.
public enum AIAccent {
    public static let colors: [Color] = [
        Color(red: 0.70, green: 0.60, blue: 0.95),
        Color(red: 0.43, green: 0.47, blue: 0.94),
        Color(red: 0.35, green: 0.78, blue: 0.78),
    ]

    public static var outline: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    public static var background: LinearGradient {
        LinearGradient(
            colors: [colors[0].opacity(0.16), colors[2].opacity(0.06)], startPoint: .topLeading,
            endPoint: .bottomTrailing)
    }

    /// A little deeper, so that a white symbol on it stays legible.
    public static var prominentFill: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.58, green: 0.44, blue: 0.92), Color(red: 0.36, green: 0.40, blue: 0.88),
                Color(red: 0.16, green: 0.52, blue: 0.55),
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The user accent, green to turquoise: what the user writes to Claude.
public enum UserAccent {
    private static let colors = [RunaColor.userAccentStart, RunaColor.userAccentEnd]

    public static var border: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    public static var background: LinearGradient {
        LinearGradient(
            colors: [colors[0].opacity(0.16), colors[1].opacity(0.10)], startPoint: .topLeading,
            endPoint: .bottomTrailing)
    }

    /// Dark enough for a white symbol, in light and dark.
    public static var prominentFill: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.08, green: 0.50, blue: 0.31), Color(red: 0.05, green: 0.46, blue: 0.53)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension View {
    /// A card with something that Claude wrote.
    public func claudeCard(cornerRadius: CGFloat = 12) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(AIAccent.background, in: shape)
            .background(RunaColor.surfaceElevated, in: shape)
            .overlay { shape.strokeBorder(AIAccent.outline.opacity(0.75)) }
    }

    /// The user's own words to Claude.
    public func userCard(cornerRadius: CGFloat = 12) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(UserAccent.background, in: shape)
            .overlay { shape.strokeBorder(UserAccent.border.opacity(0.7)) }
    }

    /// A field in which the user writes to Claude. Its frame is clearer with the focus.
    public func userField(isFocused: Bool, cornerRadius: CGFloat = 10) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(RunaColor.surfaceElevated, in: shape)
            .overlay {
                shape.strokeBorder(UserAccent.border.opacity(isFocused ? 1 : 0.6), lineWidth: isFocused ? 2 : 1)
            }
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    /// A panel over the document.
    public func floatingPanel(cornerRadius: CGFloat = 16) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // The shadow belongs to the shape alone, not to the text and fields on it.
        return background {
            shape.fill(RunaColor.surfaceElevated).shadow(color: .black.opacity(0.22), radius: 22, y: 8)
        }
        .overlay { shape.strokeBorder(RunaColor.hairline) }
    }
}

/// A small button with a light background, for choices that stand in a row.
public struct ChipButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { Chip(configuration: configuration) }

    private struct Chip: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(RunaColor.brandTint.opacity(configuration.isPressed ? 1 : 0.75), in: Capsule())
                .overlay { Capsule().strokeBorder(isHovered ? RunaColor.brandPrimary.opacity(0.6) : .clear) }
                .contentShape(Capsule())
                .onHover { isHovered = $0 }
        }
    }
}

/// A round button with a filled background, for sending.
public struct SendButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            .frame(width: 28, height: 28)
            .background(isEnabled ? AnyShapeStyle(UserAccent.prominentFill) : AnyShapeStyle(.quaternary), in: Circle())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Circle())
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 14) {
        Text("Add HTML to the export spec.").padding(10).userCard()
        Text("The export spec now names HTML too.").padding(10).claudeCard()
        Text("What should Claude change?").padding(10).userField(isFocused: true)
        HStack {
            Button("Shorter") {}.buttonStyle(ChipButtonStyle())
            Button("Send", systemImage: "arrow.up") {}.labelStyle(.iconOnly).buttonStyle(SendButtonStyle())
        }
    }
    .padding(24)
    .background(RunaColor.surfacePrimary)
}
