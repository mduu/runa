import SwiftUI

/// A ring that turns in steps while something runs, as in Sylvra. A smooth turn would redraw the window up to 120
/// times a second. With *Reduce Motion* it stands still.
public struct StepRing: View {
    private let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let stepsPerSecond = 8.0
    private static let stepsPerTurn = 12.0

    public init(size: CGFloat = 14) { self.size = size }

    public var body: some View {
        ZStack {
            Circle().strokeBorder(RunaColor.brandPrimary.opacity(0.2), lineWidth: lineWidth)
            if reduceMotion {
                arc
            } else {
                TimelineView(.periodic(from: .now, by: 1 / Self.stepsPerSecond)) { context in
                    arc.rotationEffect(.degrees(Self.angle(at: context.date)))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Text("Working"))
    }

    private var lineWidth: CGFloat { max(size / 7, 1.5) }

    private var arc: some View {
        Circle().inset(by: lineWidth / 2).trim(from: 0.05, to: 0.7)
            .stroke(
                AngularGradient(
                    colors: [RunaColor.userAccentEnd.opacity(0.1), RunaColor.userAccentEnd, RunaColor.userAccentStart],
                    center: .center, startAngle: .degrees(0), endAngle: .degrees(252)),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
    }

    /// One turn in 1.5 seconds.
    static func angle(at date: Date) -> Double {
        let step = (date.timeIntervalSinceReferenceDate * stepsPerSecond).rounded(.down)
        return step.truncatingRemainder(dividingBy: stepsPerTurn) * 360 / stepsPerTurn
    }
}

#Preview {
    HStack(spacing: 20) {
        StepRing()
        StepRing(size: 20)
        StepRing(size: 40)
    }
    .padding(30)
    .background(RunaColor.surfacePrimary)
}
