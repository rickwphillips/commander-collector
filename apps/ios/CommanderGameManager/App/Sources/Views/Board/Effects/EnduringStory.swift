import SwiftUI

/// The seat of a player with an enduring story: lamplight on old parchment at
/// the edges, and lines of script lifting off the page and fading as they
/// rise. As it appears a book opens over the seat and dissolves. It sits
/// behind the controls, like the other status scenes.
struct EnduringStory: View {
    @Environment(\.motionEnabled) private var motion
    @State private var start = Date.now

    /// How long the opening book takes to swell and fade.
    private static let openingSeconds = 1.8

    private struct Line { let x: Double; let width: Double; let rate: Double; let offset: Double; let waves: Double }
    private static let lines: [Line] = {
        var seed: UInt64 = 0x570_41E5
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        return (0..<16).map { _ in Line(x: 0.06 + next() * 0.88, width: 26 + next() * 46, rate: 0.05 + next() * 0.05, offset: next(), waves: 2 + next() * 3) }
    }()

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RadialGradient(colors: [.clear, Theme.storyAmber.opacity(0.10), Theme.storyAmber.opacity(0.30)],
                               center: .center, startRadius: min(geo.size.width, geo.size.height) * 0.25, endRadius: max(geo.size.width, geo.size.height) * 0.7)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !motion)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    Canvas { g, size in
                        for line in Self.lines {
                            // 0 at the foot of the seat, 1 at the top.
                            let rise = (t * line.rate + line.offset).truncatingRemainder(dividingBy: 1)
                            let y = size.height * (1.05 - 1.1 * rise)
                            let x0 = size.width * line.x - line.width / 2 + sin(t * 0.6 + line.offset * 6.28) * 6
                            var path = Path()
                            for step in 0...24 {
                                let u = Double(step) / 24
                                let point = CGPoint(x: x0 + u * line.width, y: y + sin(u * line.waves * 2 * .pi + line.offset * 9) * 2.4)
                                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                            }
                            // Written in at the foot, gone before the top.
                            let alpha = sin(rise * .pi) * 0.55
                            g.stroke(path, with: .color(Theme.storyAmber.opacity(alpha)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                        }
                    }
                    let p = min(1, ctx.date.timeIntervalSince(start) / Self.openingSeconds)
                    if p < 1 {
                        let size = min(geo.size.width, geo.size.height) * 0.42
                        Image(systemName: "book.fill").resizable().scaledToFit()
                            .foregroundStyle(Theme.storyAmber)
                            .frame(width: size, height: size)
                            .scaleEffect(0.6 + 0.9 * p)
                            .opacity(sin(p * .pi) * 0.9)
                            .shadow(color: Theme.brightGold.opacity(0.8), radius: size * 0.3)
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { start = .now }
    }
}
