import SwiftUI
import CommanderGameKit

/// Left column of a seat: commander damage taken from each opponent (web
/// `CommanderDamageRow`), collapsible to a 24 pt rail. Behind the rows the
/// most threatening commander's art fades in with an inset red glow.
struct CommanderDamageColumn: View {
    @Bindable var session: GameSession
    let targetIdx: Int
    @Binding var open: Bool
    @Binding var overlay: SeatOverlay?
    let glass: Bool
    let threat: ThreatSource?
    let sizes: SeatPanel.Sizes
    /// False when the column fills a phone overlay and has no rail to close.
    var showRail = true
    @Environment(GameSettingsStore.self) private var settings
    @Environment(\.compactTable) private var compact
    @Environment(\.colorScheme) private var scheme
    @State private var threatArt = CommanderArtLoader()

    private var state: GameState { session.state }
    private var me: PlayerState { state.players[targetIdx] }
    private var showPlayer: Bool { settings.showPlayerNamesInCmdDamage.contains(me.playerId) }
    private var high: Bool { (state.commanderDamage[targetIdx] ?? [:]).values.contains { $0.fromCommander >= 21 || $0.fromPartner >= 21 } }

    var body: some View {
        HStack(spacing: 0) {
            if open {
                ZStack {
                    if let threat, threat.intensity > 0 {
                        if let img = threatArt.image {
                            Color.clear.overlay(Image(uiImage: img).resizable().scaledToFill()).clipped().opacity(threat.intensity * 0.28).allowsHitTesting(false)
                        }
                        Rectangle().fill(.clear).shadow(color: Color(red: 160/255, green: 0, blue: 0).opacity(threat.intensity * 0.65), radius: 12).allowsHitTesting(false)
                            .mask(Rectangle().stroke(lineWidth: 40))
                    }
                    VStack(spacing: 0) {
                            HStack(spacing: 4) {
                                Text("CMD DAMAGE").font(.system(size: sizes.label, weight: .semibold)).kerning(0.5).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
                                if high { Text("⚠").font(.system(size: sizes.label)).foregroundStyle(Theme.danger) }
                                Spacer()
                                Button(showPlayer ? "Player" : "CMD") { settings.toggleShowPlayerName(me.playerId) }
                                    .font(.system(size: 9, weight: .semibold)).buttonStyle(.bordered).controlSize(.mini)
                            }
                            .padding(.horizontal, 4).padding(.top, 3)
                        if compact {
                            // A phone seat is too short for the rows: one chip per
                            // commander instead (name opens the snapshot, value the modal).
                            WrappingOrScrolling { tight in
                                FlowLayout(spacing: tight ? 4 : 8, rowSpacing: tight ? 4 : 6) {
                                    ForEach(state.players.indices.filter { $0 != targetIdx }, id: \.self) { src in
                                        damageChip(src, partner: false, tight: tight)
                                        if state.players[src].partner != nil { damageChip(src, partner: true, tight: tight) }
                                    }
                                }
                                .padding(tight ? 4 : 6)
                            }
                        } else {
                            CenteredOrScrolling { compact in
                                VStack(spacing: compact ? SeatPanel.compactDrawerRowSpacing : SeatPanel.drawerRowSpacing) {
                                    ForEach(state.players.indices.filter { $0 != targetIdx }, id: \.self) { src in
                                        CommanderDamageRow(session: session, targetIdx: targetIdx, sourceIdx: src, showPlayer: showPlayer, glass: glass, overlay: $overlay, sizes: sizes)
                                    }
                                }
                                .padding(.bottom, 3)
                            }
                        }
                    }
                }
                .clipped()
                .task(id: threat?.commanderName) { if let n = threat?.commanderName { threatArt.load(n) } }
            }
            if showRail { rail }
        }
    }

    private func damageChip(_ src: Int, partner: Bool, tight: Bool) -> some View {
        let source = state.players[src]
        let dmg = state.commanderDamage[targetIdx, src]
        let value = partner ? dmg.fromPartner : dmg.fromCommander
        let name = partner ? (source.partner?.name ?? "Partner") : showPlayer ? source.playerName : source.commander.name
        let isActive = state.firstPlayerIdx != nil && state.currentPlayerIdx == src && !partner
        let id = "s\(targetIdx)-cmd-\(src)" + (partner ? "-partner" : "")
        let art = partner ? (source.partner?.name ?? source.commander.name) : source.commander.name
        let artView = CommanderArt(name: art, height: tight ? 24 : 30)
            .opacity(source.isEliminated ? 0.5 : 1)
            .onTapGesture { overlay = .preview(name: art, back: .drawer(.commanderDamage)) }
        let nameView = Text(name)
            .font(.system(size: tight ? 9 : 10, weight: isActive ? .bold : .regular))
            .foregroundStyle(source.isEliminated ? .secondary : isActive ? Color.accentColor : .primary)
            .strikethrough(source.isEliminated).lineLimit(1).truncationMode(.tail)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .accessibilityIdentifier("\(id)-name")
            .onTapGesture { overlay = .snapshot(sourceIdx: src, partner: partner) }
        let valueView = Text("\(value)")
            .font(.system(size: sizes.value, weight: .bold).monospacedDigit())
            .foregroundStyle(source.isEliminated && value < 21 ? .secondary : Theme.commanderDamageValueColor(value, scheme: scheme))
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
            .accessibilityIdentifier("\(id)-value")
            .onTapGesture { overlay = .focus(.commanderDamage(sourceIdx: src, partner: partner)) }
        // Art, name, value: the opponent's commander is recognisable at a
        // glance. Tight puts the value beside the art to save a line.
        return VStack(spacing: tight ? 1 : 3) {
            if tight {
                HStack(spacing: 3) { artView; valueView }
                nameView
            } else {
                artView; nameView; valueView
            }
        }
        .frame(width: tight ? 60 : 84)
        .padding(tight ? 2 : 4)
        .background(GlassBacking(active: glass))
    }

    private var rail: some View {
        Button { open.toggle() } label: {
            Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(.secondary)
                .rotationEffect(.degrees(open ? 0 : 180))
                .frame(width: 24).frame(maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("s\(targetIdx)-cmd-rail")
    }
}

/// One opponent in the commander damage column: name (or player), `⚔` damage
/// you dealt them, their status badges, and `− n/21 +` for each of their
/// commanders. Tapping the name opens the commander snapshot.
struct CommanderDamageRow: View {
    @Bindable var session: GameSession
    let targetIdx: Int
    let sourceIdx: Int
    let showPlayer: Bool
    let glass: Bool
    @Binding var overlay: SeatOverlay?
    let sizes: SeatPanel.Sizes
    /// One line per commander: the name shares the stepper's row instead of
    /// sitting above it (the 2HG team panel, which is short of height).
    var inline = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.narrowSeat) private var narrow
    private var stepperSize: StepperSize { narrow ? sizes.stepper : sizes.damageStepper }

    private var state: GameState { session.state }
    private var source: PlayerState { state.players[sourceIdx] }
    private var viewer: PlayerState { state.players[targetIdx] }
    private var isActive: Bool { state.firstPlayerIdx != nil && state.currentPlayerIdx == sourceIdx }
    private var damage: CommanderDamage { state.commanderDamage[targetIdx, sourceIdx] }
    private var dealt: CommanderDamage { state.commanderDamage[sourceIdx, targetIdx] }

    private func valueColor(_ dmg: Int) -> Color {
        source.isEliminated && dmg < 21 ? .secondary : Theme.commanderDamageValueColor(dmg, scheme: scheme)
    }

    var body: some View {
        if inline { inlineBody } else { stackedBody }
    }

    /// Name, statuses and the dealt figure on the left, the stepper on the right.
    private var inlineBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            inlineRow(partner: false)
            if source.partner != nil { inlineRow(partner: true) }
        }
    }

    private func inlineRow(partner: Bool) -> some View {
        let value = partner ? damage.fromPartner : damage.fromCommander
        let name = partner ? (source.partner?.name ?? "") : (showPlayer ? source.playerName : source.commander.name)
        return StepperControl(value: value, color: valueColor(value),
                              max: 21, disableDec: source.isEliminated, glass: glass, size: stepperSize,
                              focus: .commanderDamage(sourceIdx: sourceIdx, partner: partner),
                              identifier: partner ? "s\(targetIdx)-cmd-\(sourceIdx)-partner" : "s\(targetIdx)-cmd-\(sourceIdx)", overlay: $overlay,
                              onChange: { session.dispatch(.commanderDamageChange(targetIdx: targetIdx, sourceIdx: sourceIdx, isPartner: partner, delta: $0)) }) {
            HStack(spacing: 6) {
                nameLabel(name, partner: partner)
                if !partner {
                    PlayerStatusBadges(player: source, size: sizes.badge, startingLife: state.startingLife, showLife: false, showTax: false, showPoison: !state.isTwoHeadedGiant, poisonDanger: state.isTwoHeadedGiant ? GameReducer.twoHeadedGiantPoisonThreshold : 10)
                        .fixedSize()
                    if dealt.total > 0 {
                        Text("\u{2694}\u{FE0E}\(viewer.partner != nil ? "\(dealt.fromCommander)/\(dealt.fromPartner)" : "\(dealt.total)")")
                            .font(.system(size: sizes.source, weight: .black))
                            .foregroundStyle(dealt.total >= 21 ? Theme.danger : Theme.dealtOrange)
                            .fixedSize()
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { overlay = .snapshot(sourceIdx: sourceIdx, partner: partner) }
        }
    }

    private var stackedBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The name has the whole row width so more of the title shows;
            // the badges, dealt figure and stepper sit underneath.
            nameLine(showPlayer ? source.playerName : source.commander.name, partner: false)
            StepperControl(value: damage.fromCommander, color: valueColor(damage.fromCommander),
                           max: 21, disableDec: source.isEliminated, glass: glass, size: stepperSize,
                           focus: .commanderDamage(sourceIdx: sourceIdx, partner: false), identifier: "s\(targetIdx)-cmd-\(sourceIdx)", overlay: $overlay,
                           footer: AnyView(statusLine),
                           onChange: { session.dispatch(.commanderDamageChange(targetIdx: targetIdx, sourceIdx: sourceIdx, isPartner: false, delta: $0)) }) {
                HStack(spacing: 8) {
                    // A narrow seat shows these under the stepper instead.
                    if !narrow { figures(scale: 1.15) }
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentShape(Rectangle())
                .onTapGesture { overlay = .snapshot(sourceIdx: sourceIdx, partner: false) }
            }
            if let partner = source.partner {
                nameLine(partner.name, partner: true)
                StepperControl(value: damage.fromPartner, color: valueColor(damage.fromPartner),
                               max: 21, disableDec: source.isEliminated, glass: glass, size: stepperSize,
                               focus: .commanderDamage(sourceIdx: sourceIdx, partner: true), identifier: "s\(targetIdx)-cmd-\(sourceIdx)-partner", overlay: $overlay,
                               onChange: { session.dispatch(.commanderDamageChange(targetIdx: targetIdx, sourceIdx: sourceIdx, isPartner: true, delta: $0)) }) {
                    Color.clear.frame(height: 1).contentShape(Rectangle())
                        .onTapGesture { overlay = .snapshot(sourceIdx: sourceIdx, partner: true) }
                }
            }
        }
    }

    /// The opponent's life, and the commander damage you have dealt them.
    @ViewBuilder private func figures(scale: CGFloat) -> some View {
        // 2HG: life is shared, and the team total is already on the panel.
        if !state.isTwoHeadedGiant {
            Text("♥\(source.life)").font(.system(size: sizes.source * scale, weight: .heavy))
                .foregroundStyle(Theme.lifeColor(source.life, startingLife: state.startingLife) ?? .accentColor)
        }
        if dealt.total > 0 {
            Text("\u{2694}\u{FE0E}\(viewer.partner != nil ? "\(dealt.fromCommander)/\(dealt.fromPartner)" : "\(dealt.total)")")
                .font(.system(size: sizes.source * scale, weight: .black))
                .foregroundStyle(dealt.total >= 21 ? Theme.danger : Theme.dealtOrange)
        }
    }

    /// The active dot, the name (which gives way first when space is short)
    /// and that commander's tax medallion.
    @ViewBuilder private func nameLabel(_ name: String, partner: Bool) -> some View {
        if isActive && !partner { Circle().fill(Color.accentColor).frame(width: 7, height: 7).shadow(color: .accentColor.opacity(0.7), radius: 2) }
        Text(name)
            // Bolder over the glass backing so the title holds up against the art.
            .font(.system(size: sizes.source, weight: isActive && !partner ? .bold : glass ? .semibold : .regular))
            .foregroundStyle(source.isEliminated ? .secondary : isActive && !partner ? Color.accentColor : .secondary)
            .strikethrough(source.isEliminated).lineLimit(1).truncationMode(.tail)
            .accessibilityIdentifier(partner ? "s\(targetIdx)-cmd-\(sourceIdx)-partner-name" : "s\(targetIdx)-cmd-\(sourceIdx)-name")
        // That commander's tax medallion sits right after its name.
        let tax = partner ? source.partnerCommanderTax : source.commanderTax
        if tax > 0 { CounterGlyph(kind: .tax, size: sizes.badge, taxValue: tax) }
    }

    /// Their other statuses, on a line beneath the stepper inside its backing.
    private var statusLine: some View {
        HStack(alignment: .top, spacing: 5) {
            if narrow { figures(scale: 0.8).fixedSize() }
            PlayerStatusBadges(player: source, size: sizes.badge, startingLife: state.startingLife, showLife: false, showTax: false, showPoison: !state.isTwoHeadedGiant, poisonDanger: state.isTwoHeadedGiant ? GameReducer.twoHeadedGiantPoisonThreshold : 10)
        }
            .padding(.horizontal, 4).padding(.top, -3).padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { overlay = .snapshot(sourceIdx: sourceIdx, partner: false) }
    }

    private func nameLine(_ name: String, partner: Bool) -> some View {
        HStack(spacing: 4) {
            nameLabel(name, partner: partner)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 2).padding(.bottom, -3)
        .contentShape(Rectangle())
        .onTapGesture { overlay = .snapshot(sourceIdx: sourceIdx, partner: partner) }
    }
}

/// Status glyph row for a player (web `PlayerStatusBadges`): monarch, city's
/// ♥life first, then monarch, blessing, initiative, tax, poison, energy, XP. Zero counters hide.
struct PlayerStatusBadges: View {
    let player: PlayerState
    var size: CGFloat = 10
    var startingLife = 40
    var showLife = true
    var showTax = true
    var showPoison = true
    var poisonDanger = 10

    var body: some View {
        FlowLayout(spacing: 5, rowSpacing: 1) { badges }.lineLimit(1)
    }

    @ViewBuilder private var badges: some View {
            if showLife { Text("♥\(player.life)").font(.system(size: size, weight: .heavy)).foregroundStyle(Theme.lifeColor(player.life, startingLife: startingLife) ?? .accentColor) }
            if player.isMonarch { ShimmerCrown(size: size, active: true).frame(width: size, height: size) }
            if player.hasCitysBlessing { CityGlyph(active: true).frame(width: size, height: size) }
            if player.hasInitiative { InitiativeGlyph().foregroundStyle(Theme.initiativeBlue).frame(width: size, height: size) }
            if player.enduringStory { StoryGlyph().frame(width: size, height: size) }
            // The tax medallion already reads "+N"; no count beside it.
            if showTax && player.commanderTax > 0 { CounterGlyph(kind: .tax, size: size, taxValue: player.commanderTax) }
            if showPoison && player.poison > 0 {
                HStack(spacing: 2) { CounterGlyph(kind: .poison, size: size, poison: player.poison, poisonDanger: poisonDanger); Text("\(player.poison)").font(.system(size: size, weight: .heavy)).foregroundStyle(player.poison >= poisonDanger ? Theme.danger : Theme.poisonGreen) }
            }
            if player.energy > 0 {
                HStack(spacing: 2) { CounterGlyph(kind: .energy, size: size); Text("\(player.energy)").font(.system(size: size, weight: .heavy)).foregroundStyle(Theme.energyCyan) }
            }
            if player.experience > 0 {
                HStack(spacing: 2) { CounterGlyph(kind: .xp, size: size); Text("\(player.experience)").font(.system(size: size, weight: .heavy)).foregroundStyle(Theme.gold) }
            }
            if player.speedValue > 0 {
                // No number: the gauge's lit segments and needle are the
                // reading, and at max speed the header's chequered flag.
                if player.hasMaxSpeed { MaxSpeedGlyph().frame(width: size * 1.2, height: size * 1.2) } else { CounterGlyph(kind: .speed, size: size, speed: player.speedValue) }
            }
    }
}

/// Right column of a seat: Commander Tax (and partner tax), Energy,
/// Experience, Poison. Collapses to a rail that shows a mini summary of the
/// non-zero counters.
struct CountersColumn: View {
    @Bindable var session: GameSession
    let idx: Int
    @Binding var open: Bool
    @Binding var overlay: SeatOverlay?
    let glass: Bool
    let poisonLethal: Int
    let sizes: SeatPanel.Sizes
    var showRail = true
    @Environment(\.compactTable) private var compact
    /// The glyph alone names the counter; its name would shrink to a letter.
    @Environment(\.narrowSeat) private var narrow

    private var p: PlayerState { session.state.players[idx] }
    private var poisonProgress: Double { min(Double(p.poison) / Double(poisonLethal), 1) }
    private var blur: CGFloat { poisonProgress > 0 ? CGFloat(pow(poisonProgress, 2.5) * 1.5) : 0 }

    var body: some View {
        HStack(spacing: 0) {
            if showRail { rail }
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    Text("COUNTERS").font(.system(size: sizes.label, weight: .semibold)).kerning(0.5).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.top, 3)
                    if compact {
                        // Phone: glyph + value chips that wrap (see CommanderDamageColumn).
                        WrappingOrScrolling { tight in
                        FlowLayout(spacing: tight ? 6 : 14, rowSpacing: tight ? 6 : 12) {
                            chip(tight: tight, CounterGlyph(kind: .tax, size: sizes.source * 1.3, taxValue: p.commanderTax), value: p.commanderTax, color: p.commanderTax > 0 ? .orange : .secondary, focus: .tax(partner: false))
                            if p.partner != nil {
                                chip(tight: tight, CounterGlyph(kind: .tax, size: sizes.source * 1.3, taxValue: p.partnerCommanderTax), value: p.partnerCommanderTax, color: p.partnerCommanderTax > 0 ? .orange : .secondary, focus: .tax(partner: true))
                            }
                            chip(tight: tight, CounterGlyph(kind: .energy, size: sizes.source * 1.3), value: p.energy, color: p.energy > 0 ? Theme.energyCyan : .secondary, focus: .energy)
                            chip(tight: tight, CounterGlyph(kind: .xp, size: sizes.source * 1.3), value: p.experience, color: p.experience > 0 ? Theme.gold : .secondary, focus: .experience)
                            chip(tight: tight, CounterGlyph(kind: .speed, size: sizes.source * 1.3, speed: p.speedValue), value: p.speedValue, color: p.speedValue > 0 ? Theme.speedRed : .secondary, focus: .speed, max: PlayerState.maxSpeed, valueText: p.speedValueText)
                            chip(tight: tight, CounterGlyph(kind: .poison, size: sizes.source * 1.3, poison: p.poison, poisonDanger: poisonLethal), value: p.poison,
                                 color: p.poison >= poisonLethal ? Theme.danger : p.poison > 0 ? Theme.poisonGreen : .secondary, focus: .poison, max: poisonLethal)
                        }
                        .padding(tight ? 4 : 10)
                        }
                    } else {
                    CenteredOrScrolling { compact in
                        VStack(spacing: compact ? SeatPanel.compactDrawerRowSpacing : SeatPanel.drawerRowSpacing) {
                            row("Commander Tax", glyph: CounterGlyph(kind: .tax, size: sizes.source, taxValue: p.commanderTax), value: p.commanderTax, color: p.commanderTax > 0 ? .orange : .secondary, focus: .tax(partner: false)) {
                                session.dispatch(.commanderTaxChange(playerIdx: idx, delta: $0, isPartner: false))
                            }
                            if let partner = p.partner {
                                row(partner.name, glyph: CounterGlyph(kind: .tax, size: sizes.source, taxValue: p.partnerCommanderTax), value: p.partnerCommanderTax, color: p.partnerCommanderTax > 0 ? .orange : .secondary, focus: .tax(partner: true)) {
                                    session.dispatch(.commanderTaxChange(playerIdx: idx, delta: $0, isPartner: true))
                                }
                            }
                            row("Energy", glyph: CounterGlyph(kind: .energy, size: sizes.source), value: p.energy, color: p.energy > 0 ? Theme.energyCyan : .secondary, focus: .energy) {
                                session.dispatch(.energyChange(playerIdx: idx, delta: $0))
                            }
                            row("Experience", glyph: CounterGlyph(kind: .xp, size: sizes.source), value: p.experience, color: p.experience > 0 ? Theme.gold : .secondary, focus: .experience, xpGlow: true) {
                                session.dispatch(.experienceChange(playerIdx: idx, delta: $0))
                            }
                            row(p.speedLabel, glyph: CounterGlyph(kind: .speed, size: sizes.source, speed: p.speedValue), value: p.speedValue, color: p.speedValue > 0 ? Theme.speedRed : .secondary, focus: .speed, max: PlayerState.maxSpeed, glow: p.hasMaxSpeed ? Theme.speedRed : nil, valueText: p.speedValueText) {
                                session.dispatch(.speedChange(playerIdx: idx, delta: $0))
                            }
                            row("Poison", glyph: CounterGlyph(kind: .poison, size: sizes.source, poison: p.poison, poisonDanger: poisonLethal), value: p.poison,
                                color: p.poison >= poisonLethal ? Theme.danger : p.poison > 0 ? Theme.poisonGreen : .secondary, focus: .poison, max: poisonLethal, pulse: p.poison == poisonLethal - 1) {
                                session.dispatch(.poisonChange(playerIdx: idx, delta: $0))
                            }
                        }
                        .padding(.horizontal, 2).padding(.bottom, 3)
                    }
                    }
                }
            }
        }
    }

    /// One counter as a tappable chip; the tap opens its focus modal.
    private func chip(tight: Bool, _ glyph: CounterGlyph, value: Int, color: Color, focus: FocusTarget, max: Int? = nil, valueText: String? = nil) -> some View {
        HStack(spacing: tight ? 5 : 8) {
            glyph
            Text(valueText ?? "\(value)")
                .font(.system(size: sizes.value * (tight ? 1.15 : 1.35), weight: .bold).monospacedDigit())
                .foregroundStyle(color)
                .blur(radius: blur)
                .accessibilityIdentifier("s\(idx)-\(focus.id)-value")
            if let max { Text("/\(max)").font(.system(size: sizes.label * 1.1)).foregroundStyle(.secondary) }
        }
        .fixedSize()
        .frame(minWidth: tight ? 46 : 72, minHeight: tight ? 34 : 40)
        .padding(.horizontal, tight ? 6 : 12).padding(.vertical, tight ? 2 : 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
        .background(GlassBacking(active: glass))
        .contentShape(Rectangle())
        .onTapGesture { overlay = .focus(focus) }
    }

    private func row(_ label: String, glyph: CounterGlyph, value: Int, color: Color, focus: FocusTarget, max: Int? = nil, pulse: Bool = false, xpGlow: Bool = false, glow: Color? = nil, valueText: String? = nil, onChange: @escaping (Int) -> Void) -> some View {
        StepperControl(value: value, valueText: valueText, color: color, max: max, reserveMax: max == nil, glass: glass, size: sizes.stepper, valueBlur: blur, focus: focus, identifier: "s\(idx)-\(focus.id)", overlay: $overlay, onChange: onChange) {
            HStack(spacing: 4) {
                glyph
                if !narrow { Text(label).font(.system(size: sizes.label)).foregroundStyle(.secondary).lineLimit(label.count > 14 ? 2 : 1).minimumScaleFactor(0.6).lineSpacing(-2)
                    .frame(maxWidth: .infinity, alignment: .leading) }
            }
            .blur(radius: blur)
        }
        .modifier(PoisonPulse(active: pulse))
        .shadow(color: glow?.opacity(0.9) ?? .clear, radius: glow == nil ? 0 : 10)
        .shadow(color: xpGlow && value > 0 ? Theme.gold.opacity(0.5 + 0.5 * min(Double(value) / 10, 1)) : .clear, radius: xpGlow && value > 0 ? 4 + 12 * min(Double(value) / 10, 1) : 0)
    }

    private var rail: some View {
        Button { open.toggle() } label: {
            VStack(spacing: 6) {
                if !open {
                    ForEach(miniSummary, id: \.0) { item in
                        VStack(spacing: 1) { item.1; Text(item.2).font(.system(size: 10, weight: .bold)).foregroundStyle(item.3) }
                    }
                }
                Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .frame(maxHeight: .infinity)
            }
            // Level with the other rail's chevron unless a summary sits above it.
            .padding(.top, open || miniSummary.isEmpty ? 0 : 6)
            .frame(width: 24).frame(maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("s\(idx)-counters-rail")
    }

    private var miniSummary: [(String, AnyView, String, Color)] {
        var items: [(String, AnyView, String, Color)] = []
        if p.commanderTax > 0 { items.append(("tax", AnyView(TaxMedallion(tax: p.commanderTax, size: 16)), "\(p.commanderTax)", .secondary)) }
        if p.partner != nil, p.partnerCommanderTax > 0 { items.append(("ptax", AnyView(TaxMedallion(tax: p.partnerCommanderTax, size: 16)), "\(p.partnerCommanderTax)", .secondary)) }
        if p.energy > 0 { items.append(("energy", AnyView(CounterGlyph(kind: .energy, size: 14)), "\(p.energy)", Theme.energyCyan)) }
        if p.experience > 0 { items.append(("xp", AnyView(CounterGlyph(kind: .xp, size: 14)), "\(p.experience)", Theme.gold)) }
        if p.speedValue > 0 { items.append(("speed", AnyView(CounterGlyph(kind: .speed, size: 12, speed: p.speedValue)), p.speedValueText ?? "\(p.speedValue)", Theme.speedRed)) }
        if p.poison > 0 { items.append(("poison", AnyView(CounterGlyph(kind: .poison, size: 11, poison: p.poison, poisonDanger: poisonLethal)), "\(p.poison)", p.poison >= poisonLethal ? Theme.danger : Theme.poisonGreen)) }
        return items
    }
}

/// Green flare in/out when poison sits one below lethal.
struct PoisonPulse: ViewModifier {
    @Environment(\.motionEnabled) private var motion
    let active: Bool
    func body(content: Content) -> some View {
        if active {
            TimelineView(.animation(minimumInterval: 1 / 20, paused: !motion)) { ctx in
                let p = (sin(ctx.date.timeIntervalSinceReferenceDate / 2.5 * 2 * .pi) + 1) / 2
                content.opacity(1 - 0.7 * p).scaleEffect(1 - 0.15 * p)
                    .shadow(color: Color(red: 0, green: 200/255, blue: 60/255).opacity(0.9 * (1 - p)), radius: 8 * (1 - p) + 2)
            }
        } else {
            content
        }
    }
}

/// Badges wrap onto further lines inside their column, like the web's
/// `flex-wrap`, instead of forcing the column wider.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    var rowSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += rowH + rowSpacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: width == .infinity ? maxX : min(maxX, width), height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > bounds.width { x = 0; y += rowH + rowSpacing; rowH = 0 }
            v.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}

/// Phone drawers: chips wrap at their normal size when the seat has the room,
/// then at a tighter size (the shared-edge seats at five and six players), and
/// scroll only when even those are too tall.
struct WrappingOrScrolling<Content: View>: View {
    @ViewBuilder let content: (_ tight: Bool) -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content(false)
            content(true)
            ScrollView(.vertical) { content(true).frame(maxWidth: .infinity, alignment: .topLeading) }.scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Drawer rows sit vertically centred when they fit the drawer, and scroll
/// when the panel is too short for them.
struct CenteredOrScrolling<Content: View>: View {
    /// Builds the rows; `compact` asks for the tighter row gap, tried before
    /// giving up on centring and scrolling instead.
    @ViewBuilder let content: (_ compact: Bool) -> Content

    var body: some View {
        // The candidates are measured bare (a flexible frame would always
        // "fit"); the outer frame centres whichever one is chosen.
        ViewThatFits(in: .vertical) {
            content(false)
            content(true)
            ScrollView(.vertical) { content(true) }.scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}
