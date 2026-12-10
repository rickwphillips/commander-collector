import SwiftUI
import CommanderGameKit

/// Day and night over the whole table (CR 731). Day lays a warm light on the
/// board; night dims it to blue under a field of slow-twinkling stars. When
/// one gives way to the other the sun or moon crosses the table. Nothing here
/// has a "top": the table is read from every side.
struct DayNightSky: View {
    let phase: DayNight?
    @Environment(\.motionEnabled) private var motion
    /// The crossing in flight: which body, and when it set out.
    @State private var transit: (phase: DayNight, start: Date)?

    static let transitSeconds = 3.2

    var body: some View {
        ZStack {
            RadialGradient(colors: [Theme.daySun.opacity(0.10), Color(hex: 0xFF9E3D).opacity(0.03)], center: .center, startRadius: 0, endRadius: 700)
                .opacity(phase == .day ? 1 : 0)
            RadialGradient(colors: [Color(hex: 0x1B2A6B).opacity(0.16), Color(hex: 0x05081F).opacity(0.28)], center: .center, startRadius: 0, endRadius: 700)
                .opacity(phase == .night ? 1 : 0)
            StarField().opacity(phase == .night ? 1 : 0)
            if let transit { CelestialTransit(phase: transit.phase, start: transit.start) }
        }
        .animation(motion ? .easeInOut(duration: 2.4) : nil, value: phase)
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

/// The sun or moon crossing the table along its long axis on a shallow arc,
/// swelling as it reaches the middle and gone by the far edge.
private struct CelestialTransit: View {
    let phase: DayNight
    let start: Date

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { ctx in
                let p = min(1, max(0, ctx.date.timeIntervalSince(start) / DayNightSky.transitSeconds))
                let eased = p * p * (3 - 2 * p)
                let size = min(geo.size.width, geo.size.height) * 0.22
                let color = phase == .day ? Theme.daySun : Theme.nightMoon
                Image(systemName: phase == .day ? "sun.max.fill" : "moon.fill")
                    .resizable().scaledToFit()
                    .foregroundStyle(color)
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(phase == .day ? p * 90 : -20))
                    .scaleEffect(0.7 + 0.5 * sin(p * .pi))
                    .shadow(color: color.opacity(0.9), radius: size * 0.35)
                    .shadow(color: color.opacity(0.5), radius: size * 0.8)
                    .opacity(sin(p * .pi))
                    .position(x: geo.size.width * (0.08 + 0.84 * eased),
                              y: geo.size.height * (0.5 - 0.12 * sin(p * .pi)))
            }
        }
    }
}

/// Fixed stars scattered over the table, each on its own slow twinkle. With
/// Motion off they hold still.
private struct StarField: View {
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
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !motion)) { ctx in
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

/// The centre strip's day/night control. Tap: neither becomes day, then day
/// and night trade places. Hold: back to neither.
struct DayNightButton: View {
    let phase: DayNight?
    let set: (DayNight?) -> Void

    private var symbol: String {
        switch phase {
        case .day: "sun.max.fill"
        case .night: "moon.stars.fill"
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
            .accessibilityValue(phase?.rawValue ?? "neither")
    }
}
