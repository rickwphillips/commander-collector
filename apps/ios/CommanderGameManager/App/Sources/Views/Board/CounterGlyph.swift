import SwiftUI
import CommanderGameKit

/// The four counter glyphs the web renders (`CounterGlyph`): Phyrexian poison
/// symbol (green, red at lethal, 1.4× the row size), the {E} energy symbol in
/// cyan, the Commander emblem in gold for experience, and the silver tax
/// medallion reading `+2×tax`.
enum CounterKind { case poison, energy, xp, tax, speed }

struct CounterGlyph: View {
    let kind: CounterKind
    var size: CGFloat = 16
    var poison = 0
    var poisonDanger = 10
    var taxValue = 0
    var speed = 0

    var body: some View {
        switch kind {
        case .poison:
            Image("phyrexian").resizable().renderingMode(.template)
                .foregroundStyle(poison >= poisonDanger ? Theme.danger : Theme.poisonGreen)
                .frame(width: size * 1.4, height: size * 1.4)
        case .energy:
            Image("energy").resizable().renderingMode(.template)
                .foregroundStyle(Theme.energyCyan)
                .frame(width: size, height: size)
        case .xp:
            Image("commander").resizable().renderingMode(.template)
                .foregroundStyle(Theme.gold)
                .frame(width: size, height: size)
        case .tax:
            TaxMedallion(tax: taxValue, size: size * 1.6)
        case .speed:
            SpeedDisc(speed: speed, size: size * 1.4)
        }
    }
}

/// Silver coin with `+N` where N is twice the tax (the generic mana it adds).
struct TaxMedallion: View {
    let tax: Int
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color(hex: 0xD0D0D0), Color(hex: 0x7A7A7A)], center: .init(x: 0.38, y: 0.35), startRadius: 0, endRadius: size * 0.7))
            Circle().strokeBorder(Color(hex: 0x3A3A3A), lineWidth: 1.2)
            Circle().inset(by: 1.2).strokeBorder(.white.opacity(0.25), lineWidth: 1).mask(Rectangle().frame(height: size * 0.5).offset(y: -size * 0.25))
            Text("+\(tax * 2)")
                .font(.system(size: size * 0.45, weight: .heavy))
                .foregroundStyle(Color(hex: 0x111111))
                .minimumScaleFactor(0.5)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
    }
}

/// Speed has no card symbol of its own, so it is an analog speedometer: four
/// segments of dial that light green, yellow, orange and red as speed climbs,
/// and a needle that swings from the lower left (no speed) to the lower right
/// (max speed, where the dial glows gold).
struct SpeedDisc: View {
    let speed: Int
    var size: CGFloat = 22

    private static let segmentColors: [Color] = [Color(hex: 0x4CD964), Color(hex: 0xFFD60A), Color(hex: 0xFF9500), Color(hex: 0xFF3B30)]
    /// The dial covers this much of the circle, open at the bottom.
    private static let sweep = 240.0
    private static let startAngle = 150.0

    private var clamped: Int { min(max(speed, 0), PlayerState.maxSpeed) }
    private var isMax: Bool { speed >= PlayerState.maxSpeed }

    var body: some View {
        let line = max(1.6, size * 0.13)
        let fraction = Double(clamped) / Double(PlayerState.maxSpeed)
        ZStack {
            ForEach(0..<PlayerState.maxSpeed, id: \.self) { i in
                let from = (Double(i) + 0.08) / Double(PlayerState.maxSpeed) * Self.sweep / 360
                let to = (Double(i) + 0.92) / Double(PlayerState.maxSpeed) * Self.sweep / 360
                Circle().inset(by: line / 2).trim(from: from, to: to)
                    .stroke(i < clamped ? Self.segmentColors[i] : Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: line, lineCap: .butt))
                    .rotationEffect(.degrees(Self.startAngle))
            }
            Capsule().fill(isMax ? Theme.brightGold : Color.primary)
                .frame(width: size * 0.4, height: max(1.2, size * 0.08))
                .offset(x: size * 0.2)
                .rotationEffect(.degrees(Self.startAngle + Self.sweep * fraction))
                .animation(.spring(response: 0.45, dampingFraction: 0.55), value: clamped)
            Circle().fill(isMax ? Theme.brightGold : Color.primary).frame(width: size * 0.18, height: size * 0.18)
        }
        .frame(width: size, height: size)
        .offset(y: size * 0.08)
        .shadow(color: isMax ? Theme.brightGold.opacity(0.8) : .clear, radius: isMax ? 3 : 0)
    }
}

extension PlayerState {
    /// What the speed counter is called: the game's own words at each end.
    /// The counter reads MAX at max speed, not 4.
    var speedValueText: String? { hasMaxSpeed ? "MAX" : nil }
    var speedLabel: String { hasMaxSpeed ? "Max Speed!" : speedValue == 0 ? "Start Your Engines!" : "Speed" }
}

/// Chequered flag: the player has max speed.
struct MaxSpeedGlyph: View {
    var body: some View {
        Image(systemName: "flag.checkered").resizable().scaledToFit().foregroundStyle(Theme.speedRed)
    }
}

/// A scroll for the enduring story, amber when held.
struct StoryGlyph: View {
    var active = true
    var body: some View {
        Image(systemName: "scroll.fill").resizable().scaledToFit()
            .foregroundStyle(active ? Theme.storyAmber : Color.secondary.opacity(0.4))
    }
}

/// Crown, as the web's `CrownIcon` path.
struct CrownGlyph: View {
    var body: some View {
        Image(systemName: "crown.fill").resizable().scaledToFit()
    }
}

/// City skyline for City's Blessing, purple gradient when active.
struct CityGlyph: View {
    var active = true
    var body: some View {
        Image(systemName: "building.2.crop.circle.fill").resizable().scaledToFit()
            .foregroundStyle(active
                ? AnyShapeStyle(LinearGradient(colors: [Theme.cityMagenta, Theme.cityPurple, Theme.cityIndigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                : AnyShapeStyle(Color.secondary.opacity(0.4)))
    }
}

/// Castle for the initiative.
struct InitiativeGlyph: View {
    var body: some View {
        Image(systemName: "building.columns.fill").resizable().scaledToFit()
    }
}
