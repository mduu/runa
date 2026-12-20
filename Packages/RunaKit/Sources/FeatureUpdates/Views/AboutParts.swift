import DesignSystem
import SwiftUI

/// The colours of the About window, for light and dark.
struct AboutInk {
    let isDark: Bool

    init(_ scheme: ColorScheme) { isDark = scheme == .dark }

    /// Text and lines at a strength.
    func text(_ opacity: Double) -> Color { .primary.opacity(opacity) }

    var label: Color { isDark ? RunaColor.accentEmber.opacity(0.9) : RunaColor.brandPrimary }
    var titleColors: [Color] { isDark ? [.white, RunaColor.brandPrimary] : [RunaColor.brandPrimary, .primary] }
    var versionColors: [Color] { isDark ? [.white, RunaColor.accentEmber] : [.primary, RunaColor.brandPrimary] }
    var shadow: Color { isDark ? .black.opacity(0.45) : RunaColor.brandPrimary.opacity(0.28) }
}

/// One bundled project: name, purpose, license chip, link, and its license text on demand.
struct AcknowledgementCard: View {
    let acknowledgement: Acknowledgement
    let isExpanded: Bool
    let toggle: () -> Void
    let open: (URL) -> Void
    @State private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = AboutInk(colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 10) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(RunaColor.brandPrimary)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 7).fill(RunaColor.brandPrimary.opacity(0.16)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(acknowledgement.name)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(ink.text(1))
                        Text(acknowledgement.purpose)
                            .font(.caption)
                            .foregroundStyle(ink.text(0.58))
                    }
                    Spacer(minLength: 8)
                    Text(acknowledgement.license)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(ink.text(0.75))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(RunaColor.brandTint))
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(ink.text(0.45))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isExpanded ? "Hide the license" : "Show the license")
            .accessibilityLabel("\(acknowledgement.name), \(acknowledgement.license)")

            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView {
                        Text(acknowledgement.notice)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(ink.text(0.72))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(height: 150)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(ink.text(0.05)))
                    if let url = acknowledgement.url {
                        Button {
                            open(url)
                        } label: {
                            Label(
                                url.absoluteString.replacingOccurrences(of: "https://", with: ""),
                                systemImage: "arrow.up.right")
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                        .tint(RunaColor.brandPrimary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(cardFill(ink))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ink.text(ink.isDark ? 0.08 : 0.1))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { isHovering = $0 }
    }

    private func cardFill(_ ink: AboutInk) -> Color {
        let isLifted = isHovering || isExpanded
        return RunaColor.surfaceElevated.opacity(isLifted ? 0.95 : 0.7)
    }
}

/// The canvas with a fjord glow behind the icon and a faint ember one. The glows drift slowly, as in Sylvra and Mina.
/// They stand still with Reduce Motion.
struct AboutBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if reduceMotion {
                canvas(time: 0)
            } else {
                // A low frame rate is plenty for a drift this slow.
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    canvas(time: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .ignoresSafeArea()
    }

    private func canvas(time: TimeInterval) -> some View {
        let isDark = colorScheme == .dark
        // Incommensurate periods (about 13, 17 and 23 s), so the pattern never visibly repeats.
        let main = UnitPoint(x: 0.5 + 0.10 * sin(time / 13 * 2 * .pi), y: 0.08 + 0.05 * cos(time / 17 * 2 * .pi))
        let glow = UnitPoint(x: 0.88 + 0.10 * cos(time / 23 * 2 * .pi), y: 0.02 + 0.06 * sin(time / 13 * 2 * .pi))
        let deep = UnitPoint(x: 0.05 + 0.15 * sin(time / 17 * 2 * .pi), y: 0.95 - 0.08 * cos(time / 23 * 2 * .pi))
        let breathe = 1 + 0.06 * sin(time / 11 * 2 * .pi)
        return ZStack {
            RunaColor.surfacePrimary
            RadialGradient(
                colors: [RunaColor.brandPrimary.opacity(isDark ? 0.32 : 0.22), RunaColor.brandPrimary.opacity(0)],
                center: main, startRadius: 0, endRadius: 330 * breathe)
            RadialGradient(
                colors: [RunaColor.accentEmber.opacity(isDark ? 0.10 : 0.18), RunaColor.accentEmber.opacity(0)],
                center: glow, startRadius: 0, endRadius: 220)
            RadialGradient(
                colors: [RunaColor.brandPrimary.opacity(isDark ? 0.3 : 0.2), RunaColor.brandPrimary.opacity(0)],
                center: deep, startRadius: 0, endRadius: 300 / breathe)
        }
    }
}

/// A hairline that fades out towards both ends.
struct AboutHairline: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(
            colors: [RunaColor.hairline.opacity(0), RunaColor.hairline, RunaColor.hairline.opacity(0)],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(height: 1)
    }
}

/// Capsule buttons on the canvas: the prominent one in the brand colour, the other on the elevated surface.
struct AboutCapsuleButtonStyle: ButtonStyle {
    let isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        AboutCapsule(configuration: configuration, isProminent: isProminent)
    }

    private struct AboutCapsule: View {
        let configuration: Configuration
        let isProminent: Bool
        @State private var isHovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            configuration.label
                .font(.callout.weight(.medium))
                .foregroundStyle(isProminent ? RunaColor.surfacePrimary : Color.primary.opacity(0.9))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background {
                    if isProminent {
                        Capsule().fill(RunaColor.brandPrimary)
                    } else {
                        Capsule().fill(RunaColor.surfaceElevated.opacity(isHovering ? 1 : 0.75))
                    }
                }
                .overlay(
                    Capsule().strokeBorder(isProminent ? RunaColor.surfacePrimary.opacity(0.25) : RunaColor.hairline)
                )
                .shadow(
                    color: isProminent
                        ? RunaColor.brandPrimary.opacity(isHovering ? 0.5 : 0.3) : RunaColor.brandPrimary.opacity(0),
                    radius: isHovering ? 12 : 8, y: 3
                )
                .brightness(isProminent && isHovering ? 0.06 : 0)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .contentShape(Capsule())
                .onHover { hovering in
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) { isHovering = hovering }
                }
        }
    }
}
