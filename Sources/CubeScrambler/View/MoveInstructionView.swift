import SwiftUI

/// The move you are being asked to make, spelled out.
///
/// The notation alone is the problem this app exists to fix, so it never appears on its
/// own: the glyph is always paired with a plain instruction - which part of the cube, which
/// colour its centre is, and which way it goes - as you see it holding the cube.
struct MoveInstructionView: View {
    /// The panel is always this tall, whatever the move says. If it grew for a long
    /// instruction - a back turn carries an extra line - the cube above it would shrink and
    /// jump on every step. `InstructionPanelTests` checks every move fits.
    static let height: CGFloat = 178

    let move: Move?
    let step: Int          // 1-based position of this move in the scramble
    let total: Int
    let isComplete: Bool
    let hold: Hold
    /// Off only in tests, to measure how tall the content wants to be.
    var fixedHeight = true

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            glyph
            if let move {
                let instruction = move.instruction
                VStack(alignment: .leading, spacing: 6) {
                    // One run of text on one line, shrinking rather than wrapping, so the
                    // symbol always sits right after the last word.
                    (Text(instruction.sentence + " ")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                     + Text(instruction.symbol)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(Palette.accent))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(instruction.detail)
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note = instruction.reversalNote {
                        Text(note)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.accent)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if step == 1 {
                        Text(hold.reminder)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Palette.accent)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isComplete ? "Scrambled \u{2014} ready to solve."
                                    : "Start with a solved cube.")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                    Text(isComplete ? "Check your cube against the six faces on the right."
                                    : hold.instruction + " Then press \u{2192} for the first turn.")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let move { faceTile(for: move) }
            counter
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: fixedHeight ? MoveInstructionView.height : nil)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(move == nil ? Color.secondary.opacity(0.25) : Palette.accent.opacity(0.55),
                              lineWidth: 1.5)
        )
    }

    /// The turning side drawn as if you were looking straight at it, with the rotation
    /// on it. For the back that is the green face seen from behind, so B\u{2032} shows a
    /// counterclockwise arrow here even though the arrows on the 3D cube - which you see
    /// from the front - go round the other way.
    private func faceTile(for move: Move) -> some View {
        let color = hold.color(of: move.face)
        return VStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Palette.color(color))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.35), lineWidth: 1))
                TurnArrowIcon(quarterTurns: move.signedQuarterTurns)
                    .padding(9)
            }
            .frame(width: 58, height: 58)
            Text("looking at\nthe \(color.name) side")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var glyph: some View {
        Text(move?.prettyNotation ?? "\u{2713}")
            .font(.system(size: 46, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(move == nil ? Color.secondary : Palette.accent)
            .frame(minWidth: 74, alignment: .leading)
    }

    @ViewBuilder private var counter: some View {
        if total > 0 {
            VStack(alignment: .trailing, spacing: 2) {
                Text(move == nil ? (isComplete ? "done" : "ready") : "Move \(step)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Text("of \(total)")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A bold circular arrow drawn by hand. The SF Symbols and the \u{21BB}/\u{21BA} glyphs are
/// small "undo"-style hooks whose direction is easy to misread at a glance; this is a big
/// three-quarter loop with a large head, so which way round it goes is obvious.
///
/// `quarterTurns` is 1 for clockwise, -1 for counterclockwise and 2 for a half turn,
/// which gets a head on both ends.
struct TurnArrowIcon: View {
    let quarterTurns: Int

    /// Points along the arc in view coordinates (y down), from tail to head. Angles are
    /// ordinary maths angles - counterclockwise positive - so the loop reads the way it
    /// is named.
    static func arcPoints(quarterTurns: Int, centre: CGPoint, radius: CGFloat,
                          steps: Int = 60) -> [CGPoint] {
        // The gap sits at the top, so the head lands at the top whichever way it goes.
        // A half turn has a head on each end, so its gap is centred and wider, with the
        // two heads facing each other across it.
        let start: Double, end: Double
        switch quarterTurns {
        case -1: end = 110; start = end - 280
        case 1: end = 70; start = end + 280
        default: start = 145; end = 395
        }
        return (0...steps).map { i in
            let degrees = start + (end - start) * Double(i) / Double(steps)
            let a = degrees * .pi / 180
            return CGPoint(x: centre.x + radius * CGFloat(cos(a)),
                           y: centre.y - radius * CGFloat(sin(a)))
        }
    }

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let line = side * 0.13
            let radius = side / 2 - line * 1.4
            let points = TurnArrowIcon.arcPoints(quarterTurns: quarterTurns,
                                                 centre: centre, radius: radius)
            let ink = GraphicsContext.Shading.color(.black.opacity(0.82))

            var arc = Path()
            arc.addLines(points)
            context.stroke(arc, with: ink, style: StrokeStyle(lineWidth: line, lineCap: .butt))

            func head(at tip: CGPoint, from before: CGPoint) {
                let dx = tip.x - before.x, dy = tip.y - before.y
                let length = max(hypot(dx, dy), 0.0001)
                let along = CGPoint(x: dx / length, y: dy / length)
                let across = CGPoint(x: -along.y, y: along.x)
                let headLength = line * 2.1, halfWidth = line * 1.25
                let point = CGPoint(x: tip.x + along.x * headLength, y: tip.y + along.y * headLength)
                var triangle = Path()
                triangle.move(to: point)
                triangle.addLine(to: CGPoint(x: tip.x + across.x * halfWidth, y: tip.y + across.y * halfWidth))
                triangle.addLine(to: CGPoint(x: tip.x - across.x * halfWidth, y: tip.y - across.y * halfWidth))
                triangle.closeSubpath()
                context.fill(triangle, with: ink)
            }
            head(at: points[points.count - 1], from: points[points.count - 2])
            if quarterTurns == 2 { head(at: points[0], from: points[1]) }
        }
    }
}
