import SwiftUI
import CommanderGameKit

/// One thunder clip and the lightning that goes with it: a flash on each of
/// its loudest cracks, in seconds from the start of the clip. Never more than
/// three flashes in any second.
struct LightningStrike {
    let clip: String
    let flashes: [(at: Double, strength: Double)]

    static let all = [
        LightningStrike(clip: "thunder-1", flashes: [(0.55, 0.7), (1.1, 1), (4.3, 0.6)]),
        LightningStrike(clip: "thunder-2", flashes: [(0.6, 0.8), (1.6, 0.5)]),
        LightningStrike(clip: "thunder-3", flashes: [(0.4, 0.9), (4.9, 0.6)]),
    ]
}

/// A strike in progress.
struct Lightning: Equatable {
    let strike: LightningStrike
    let start: Date
    /// Where on the table it lights up brightest.
    let center = UnitPoint(x: .random(in: 0.15...0.85), y: .random(in: 0.2...0.8))

    static func == (a: Lightning, b: Lightning) -> Bool { a.start == b.start }

    var end: Date { start.addingTimeInterval((strike.flashes.last?.at ?? 0) + 1) }

    /// How bright it is at a moment, 0...1: up at once, gone in half a second.
    func brightness(at date: Date) -> Double {
        let t = date.timeIntervalSince(start)
        return strike.flashes.map { f in
            let dt = t - f.at
            return dt < 0 ? 0 : f.strength * min(1, dt / 0.03) * exp(-dt * 7)
        }.max() ?? 0
    }
}

/// Day and night over the whole table (CR 731). Day lays a warm light on the
/// board; night dims it to blue under a field of slow-twinkling stars. When
/// one gives way to the other the sun or moon crosses the table. Nothing here
/// has a "top": the table is read from every side, so rain is seen from above,
/// as drops landing and spreading into rings.
struct DayNightSky: View {
    let phase: DayNight?
    let raining: Bool
    var lightning: Lightning?
    @Environment(\.motionEnabled) private var motion
    @Environment(\.accessibilityDimFlashingLights) private var dimFlashes
    /// The crossing in flight: which body, and when it set out.
    @State private var transit: (phase: DayNight, start: Date)?

    static let transitSeconds = 3.2

    var body: some View {
        ZStack {
            RadialGradient(colors: [Theme.daySun.opacity(0.10), Color(hex: 0xFF9E3D).opacity(0.03)], center: .center, startRadius: 0, endRadius: 700)
                .opacity(phase == .day ? 1 : 0)
            RadialGradient(colors: [Color(hex: 0x1B2A6B).opacity(0.16), Color(hex: 0x05081F).opacity(0.28)], center: .center, startRadius: 0, endRadius: 700)
                .opacity(phase == .night ? 1 : 0)
            // Rain dulls the light, and its clouds hide the stars.
            StarField(visible: phase == .night && !raining).opacity(phase == .night && !raining ? 1 : 0)
            if raining, let phase { CloudCover(phase: phase).id(phase).transition(.opacity) }
            Color(hex: 0x4A6078).opacity(raining ? 0.14 : 0)
            if raining { Rainfall().transition(.opacity) }
            if let transit { CelestialTransit(phase: transit.phase, start: transit.start, storm: raining, lightning: dimFlashes ? nil : lightning) }
            if let lightning, motion, !dimFlashes { LightningFlash(lightning: lightning).id(lightning.start) }
        }
        .animation(motion ? .easeInOut(duration: 2.4) : nil, value: phase)
        .animation(motion ? .easeInOut(duration: 2.4) : nil, value: raining)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: phase) { _, new in
            guard motion, let new else { transit = nil; return }
            let start = Date.now
            transit = (new, start)
            Task {
                try? await Task.sleep(for: .seconds(Self.transitSeconds))
                if transit?.start == start { transit = nil }
            }
        }
    }
}

/// The whole table lit by a strike, brightest round where it fell.
private struct LightningFlash: View {
    let lightning: Lightning
    @State private var over = false

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: over)) { ctx in
                let b = over ? 0 : lightning.brightness(at: ctx.date)
                RadialGradient(colors: [Color(hex: 0xF2F6FF).opacity(0.6 * b), Color(hex: 0xC9D8FF).opacity(0.28 * b)],
                               center: lightning.center, startRadius: 0, endRadius: max(geo.size.width, geo.size.height) * 0.7)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(lightning.end.timeIntervalSinceNow))
            over = true
        }
    }
}

/// The sun or moon crossing the table along its long axis on a shallow arc,
/// swelling as it reaches the middle and gone by the far edge. In the rain it
/// is a storm cloud, with the moon behind it at night, lit by the lightning.
private struct CelestialTransit: View {
    let phase: DayNight
    let start: Date
    let storm: Bool
    let lightning: Lightning?

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { ctx in
                let p = min(1, max(0, ctx.date.timeIntervalSince(start) / DayNightSky.transitSeconds))
                let eased = p * p * (3 - 2 * p)
                let size = min(geo.size.width, geo.size.height) * 0.22
                let color = phase == .day ? Theme.daySun : Theme.nightMoon
                let flash = storm ? lightning?.brightness(at: ctx.date) ?? 0 : 0
                let glow = storm ? Color(hex: 0xDCE8FF).opacity(0.25 + 0.75 * flash) : color
                ZStack {
                    if !storm || phase == .night {
                        Image(systemName: phase == .day ? "sun.max.fill" : "moon.fill")
                            .resizable().scaledToFit()
                            .foregroundStyle(color)
                            .frame(width: size, height: size)
                            .rotationEffect(.degrees(phase == .day ? p * 90 : -20))
                            .offset(x: storm ? size * 0.4 : 0, y: storm ? -size * 0.35 : 0)
                    }
                    if storm { StormCloud(size: size, flash: flash) }
                }
                    .scaleEffect(0.7 + 0.5 * sin(p * .pi))
                    .shadow(color: glow.opacity(0.9), radius: size * 0.35)
                    .shadow(color: glow.opacity(0.5), radius: size * 0.8)
                    .opacity(sin(p * .pi))
                    .position(x: geo.size.width * (0.08 + 0.84 * eased),
                              y: geo.size.height * (0.5 - 0.12 * sin(p * .pi)))
            }
        }
    }
}

/// A dark cloud that lights up from inside, with a bolt under it, on a flash.
private struct StormCloud: View {
    let size: Double
    let flash: Double

    var body: some View {
        ZStack {
            Image(systemName: "bolt.fill").resizable().scaledToFit()
                .foregroundStyle(Theme.daySun)
                .frame(height: size * 0.75)
                .offset(y: size * 0.55)
                .opacity(min(1, flash * 2))
            Image(systemName: "cloud.fill").resizable().scaledToFit()
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0x8C9BB3), Color(hex: 0x56647C)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    Image(systemName: "cloud.fill").resizable().scaledToFit().foregroundStyle(Color(hex: 0xF4F8FF)).opacity(min(1, flash * 1.2))
                }
                .frame(width: size * 1.35)
        }
    }
}

/// Fixed stars scattered over the table, each on its own slow twinkle. With
/// Motion off they hold still.
private struct StarField: View {
    /// The stars stay in the tree by day so they can fade in and out, but
    /// they only twinkle (and only redraw) while they can be seen.
    let visible: Bool
    @Environment(\.motionEnabled) private var motion

    private struct Star { let x: Double; let y: Double; let size: Double; let rate: Double; let offset: Double }
    private static let stars: [Star] = {
        var seed: UInt64 = 0x5EED_CAFE
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        return (0..<90).map { _ in Star(x: next(), y: next(), size: 1 + next() * 2.2, rate: 0.4 + next() * 1.1, offset: next() * 6.28) }
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !motion || !visible)) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                for s in Self.stars {
                    let twinkle = motion ? 0.35 + 0.65 * (0.5 + 0.5 * sin(t * s.rate + s.offset)) : 0.7
                    let rect = CGRect(x: s.x * size.width - s.size / 2, y: s.y * size.height - s.size / 2, width: s.size, height: s.size)
                    g.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.55 * twinkle)))
                }
            }
        }
    }
}

/// Rain clouds drifting slowly along the table, each a cluster of soft puffs:
/// grey by day, blue and lit faintly by the moon at night. With Motion off they hold still.
private struct CloudCover: View {
    let phase: DayNight
    @Environment(\.motionEnabled) private var motion

    private struct Puff { let dx: Double; let dy: Double; let r: Double }
    private struct Cloud { let x: Double; let y: Double; let scale: Double; let speed: Double; let puffs: [Puff] }
    private static let clouds: [Cloud] = {
        var seed: UInt64 = 0xC10D_5EED
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let count = 11
        return (0..<count).map { i in
            let puffs = (0..<8).map { p -> Puff in
                // Strung out sideways, fattest in the middle.
                let along = (Double(p) + 0.5) / 8 * 2 - 1
                return Puff(dx: along * 1.25 + (next() - 0.5) * 0.2, dy: (next() - 0.5) * 0.55, r: 0.34 + (1 - along * along) * 0.28 + next() * 0.1)
            }
            return Cloud(x: (Double(i) + next() * 0.7) / Double(count), y: (Double(i * 4 % count) + 0.5) / Double(count),
                         scale: 0.13 + next() * 0.09, speed: 0.004 + next() * 0.005, puffs: puffs)
        }
    }()
    private static let dayShading = Gradient(stops: [
        .init(color: Color(hex: 0xC3CBD6), location: 0), .init(color: Color(hex: 0x939EAD), location: 0.55), .init(color: Color(hex: 0x7C8797).opacity(0), location: 1),
    ])
    private static let nightShading = Gradient(stops: [
        .init(color: Color(hex: 0xA9B8D6), location: 0), .init(color: Color(hex: 0x7587AD), location: 0.55), .init(color: Color(hex: 0x5A6C94).opacity(0), location: 1),
    ])

    var body: some View {
        let shading = phase == .day ? Self.dayShading : Self.nightShading
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !motion)) { ctx in
            Canvas { g, size in
                let t = motion ? ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400) : 0
                for c in Self.clouds {
                    let unit = c.scale * min(size.width, size.height) * 1.1
                    // Off one end and back in at the other.
                    let margin = unit * 2
                    let x = (c.x + t * c.speed).truncatingRemainder(dividingBy: 1) * (size.width + margin * 2) - margin
                    g.drawLayer { layer in
                        layer.opacity = 0.3
                        // One layer, so overlapping puffs read as one cloud.
                        layer.drawLayer { cloud in
                            for p in c.puffs {
                                let center = CGPoint(x: x + p.dx * unit, y: c.y * size.height + p.dy * unit), r = p.r * unit
                                cloud.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                                           with: .radialGradient(shading, center: center, startRadius: 0, endRadius: r))
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Raindrops landing all over the table: each one a bright fleck that spreads
/// into a fading ring, then lands again somewhere else. With Motion off they
/// hold still.
private struct Rainfall: View {
    @Environment(\.motionEnabled) private var motion
    @Environment(\.colorScheme) private var scheme

    private static let drops = 110

    /// A steady pseudo-random value in 0..<1 for a drop's nth landing.
    private static func noise(_ drop: Int, _ landing: Int, _ salt: Int) -> Double {
        var h = UInt64(truncatingIfNeeded: drop &* 73_856_093 ^ landing &* 19_349_663 ^ salt &* 83_492_791)
        h = (h ^ (h >> 30)) &* 0xBF58_476D_1CE4_E5B9
        h = (h ^ (h >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((h ^ (h >> 31)) >> 11) / Double(1 << 53)
    }

    var body: some View {
        let color = scheme == .dark ? Color(hex: 0xB9D8F5) : Color(hex: 0x3F6E9C)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !motion)) { ctx in
            Canvas { g, size in
                let now = motion ? ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400) : 0
                for i in 0..<Self.drops {
                    let period = 0.9 + Self.noise(i, 0, 1) * 0.9
                    let t = now / period + Self.noise(i, 0, 2)
                    let landing = Int(t), p = t - Double(landing)
                    let at = CGPoint(x: Self.noise(i, landing, 3) * size.width, y: Self.noise(i, landing, 4) * size.height)
                    let reach = 7 + Self.noise(i, landing, 5) * 13
                    func ring(_ q: Double, _ strength: Double) {
                        guard q > 0 else { return }
                        let r = reach * (1 - (1 - q) * (1 - q))
                        g.stroke(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)),
                                 with: .color(color.opacity(strength * (1 - q))), lineWidth: 1.2)
                    }
                    ring(p, 0.5)
                    ring((p - 0.25) / 0.75 * 0.6, 0.3 * (1 - p))
                    if p < 0.12 { g.fill(Path(ellipseIn: CGRect(x: at.x - 1.5, y: at.y - 1.5, width: 3, height: 3)), with: .color(color.opacity(0.8))) }
                }
            }
        }
    }
}

/// The centre strip's day/night control. Tap: neither becomes day, then day
/// and night trade places. Hold: back to neither.
struct DayNightButton: View {
    let phase: DayNight?
    let raining: Bool
    let set: (DayNight?) -> Void

    private var symbol: String {
        switch phase {
        case .day: raining ? "cloud.sun.rain.fill" : "sun.max.fill"
        case .night: raining ? "cloud.moon.rain.fill" : "moon.stars.fill"
        case nil: "sun.horizon"
        }
    }
    private var color: Color {
        switch phase {
        case .day: Theme.daySun
        case .night: Theme.nightMoon
        case nil: .secondary
        }
    }

    var body: some View {
        Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(color)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 36, height: 36)
            .overlay { HoldOrTap(onTap: { set(phase == .day ? .night : .day) }, onHold: { set(nil) }) }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("dayNight")
            .accessibilityLabel("Day and night")
            .accessibilityValue(phase.map { (raining ? "rainy " : "") + $0.rawValue } ?? "neither")
    }
}
