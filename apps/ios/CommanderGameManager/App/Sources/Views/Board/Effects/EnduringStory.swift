import SwiftUI

/// Another player's enduring story, come to this seat: a sheet of old
/// parchment for each of them, lying at an angle behind the controls, with
/// their commander's portrait and lines of script nobody can read. It lands
/// boldly, then fades back so the seat stays legible. The player who holds
/// the story gets nothing on their own seat.
///
/// The parchment is "Old Parchment Paper" by cron
/// (opengameart.org/content/old-parchment-paper), released CC0.
struct StoryParchments: View {
    /// Commanders of the other players who have an enduring story.
    let commanders: [String]

    /// One sheet leaves the controls readable; from two the seat puts the
    /// glass backing behind them.
    static let glassAt = 2

    /// Each sheet's turn and its nudge off centre, as fractions of the sheet.
    private static let lays: [(degrees: Double, x: Double, y: Double)] = [(-9, 0, 0), (7, 0.16, 0.06), (-17, -0.16, 0.05)]

    var body: some View {
        GeometryReader { geo in
            let width = min(geo.size.width * 0.62, geo.size.height * 1.1)
            ZStack {
                ForEach(Array(commanders.prefix(Self.lays.count).enumerated()), id: \.element) { i, name in
                    let lay = Self.lays[i]
                    StoryParchment(commander: name, width: width, degrees: lay.degrees)
                        .offset(x: width * lay.x, y: width * lay.y)
                        .transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct StoryParchment: View {
    let commander: String
    let width: CGFloat
    let degrees: Double
    @Environment(\.motionEnabled) private var motion
    @State private var loader = CommanderArtLoader()
    @State private var landed = false
    @State private var settled = false

    private static let sheet: UIImage? = Bundle.main.path(forResource: "parchment", ofType: "png").flatMap { UIImage(contentsOfFile: $0) }
    private static let ink = Color(hex: 0x3B2412)
    /// How long the sheet stays bold before it fades back.
    private static let boldSeconds = 3.5

    var body: some View {
        let height = width * 0.75
        let artW = width * 0.3, artH = artW * 457 / 626
        let pad = width * 0.12
        ZStack(alignment: .topLeading) {
            if let sheet = Self.sheet {
                Image(uiImage: sheet).resizable().frame(width: width, height: height)
            } else {
                RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xE3CC9A)).frame(width: width, height: height)
            }
            Script(seed: commander.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) }, indent: artW + pad * 0.4, indentDepth: artH + pad * 0.25)
                .stroke(Self.ink.opacity(0.75), style: StrokeStyle(lineWidth: max(0.8, width * 0.006), lineCap: .round, lineJoin: .round))
                .frame(width: width - 2 * pad, height: height - 2 * pad)
                .offset(x: pad, y: pad)
            if let art = loader.image {
                Image(uiImage: art).resizable().scaledToFill()
                    .frame(width: artW, height: artH).clipped()
                    .saturation(0.45).colorMultiply(Color(hex: 0xE9D3A4))
                    .overlay(Rectangle().strokeBorder(Self.ink.opacity(0.8), lineWidth: max(1, width * 0.008)))
                    .offset(x: pad, y: pad)
                    .transition(.opacity)
            }
        }
        .frame(width: width, height: height)
        .rotation3DEffect(.degrees(24), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .rotationEffect(.degrees(degrees))
        .shadow(color: .black.opacity(0.55), radius: width * 0.03, x: width * 0.015, y: width * 0.03)
        .scaleEffect(landed ? 1 : 0.55)
        .opacity(landed ? (settled ? 0.34 : 0.95) : 0)
        .task(id: commander) { loader.load(commander) }
        .animation(.easeIn(duration: 0.6), value: loader.image == nil)
        .onAppear {
            guard motion else { landed = true; settled = true; return }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.62)) { landed = true }
            withAnimation(.easeInOut(duration: 1.6).delay(Self.boldSeconds)) { settled = true }
        }
    }
}

/// Lines of handwriting that say nothing: jittering strokes broken into
/// words, the first lines indented to leave room for the portrait.
private struct Script: Shape {
    let seed: UInt64
    let indent: CGFloat
    let indentDepth: CGFloat

    func path(in rect: CGRect) -> Path {
        var state = seed
        func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(state >> 11) / CGFloat(1 << 53)
        }
        var path = Path()
        let lineGap = rect.height / 11
        let amp = lineGap * 0.22
        var y = lineGap * 0.6
        while y < rect.height {
            var x = y < indentDepth ? indent : 0
            // The last line of a paragraph stops short.
            let end = rect.width * (next() < 0.2 ? 0.35 + next() * 0.4 : 1)
            while x < end - rect.width * 0.05 {
                let wordEnd = min(end, x + rect.width * (0.05 + next() * 0.13))
                path.move(to: CGPoint(x: x, y: y))
                while x < wordEnd {
                    x += amp * (0.5 + next() * 0.7)
                    path.addLine(to: CGPoint(x: x, y: y + (next() - 0.5) * 2 * amp))
                }
                x += rect.width * 0.025
            }
            y += lineGap
        }
        return path
    }
}
