import SwiftUI
import CommanderGameKit

/// The `+` menu (web "game state submenu"): Monarch / Initiative / City's
/// Blessing rows with reminder text, Concede (with a turn number and an
/// "are you sure"), Undo Concede once eliminated.
struct StateMenuOverlay: View {
    @Bindable var session: GameSession
    let idx: Int
    @Binding var overlay: SeatOverlay?
    @Binding var concedeTurn: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.compactTable) private var compact
    @State private var rulesOpen: String?
    /// Row height: a phone seat fits the six rows only with slim padding.
    private var rowPad: CGFloat { compact ? 3 : 10 }

    private var p: PlayerState { session.state.players[idx] }
    private var confirming: Bool { overlay == .concedeConfirm }

    var body: some View {
        ZStack {
            Theme.overlayBackground(scheme).onTapGesture { overlay = nil }
            VStack(spacing: 8) {
                // Taller than a small seat: the rows scroll, and stay put when
                // they fit.
                ViewThatFits(in: .vertical) {
                    rows
                    ScrollViewReader { proxy in
                        ScrollView(.vertical) { rows }
                            .scrollIndicators(.visible)
                            .scrollIndicatorsFlash(onAppear: true)
                            .onChange(of: confirming) { _, on in if on { withAnimation { proxy.scrollTo("concede", anchor: .center) } } }
                    }
                }
                .frame(maxWidth: 240)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.menuBackground(scheme)))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.12)))
                if !compact { Text("tap outside to close").font(.caption2).foregroundStyle(.tertiary) }
            }
            .padding(compact ? 4 : 12)
            // A phone seat has no "outside" to tap: the menu fills it, so it
            // gets its own close button in a gutter beside the rows.
            .padding(.trailing, compact ? 32 : 0)
            if compact {
                Button { overlay = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.secondary)
                        .frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("s\(idx)-menu-close")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            statusRow("Monarch", color: Theme.gold, active: p.isMonarch, rules: RulesText.monarch, glyph: AnyView(Image(systemName: "crown.fill").foregroundStyle(p.isMonarch ? Theme.gold : .secondary))) {
                session.dispatch(.toggleMonarch(playerIdx: idx))
            }
            Divider()
            statusRow("Initiative", color: Theme.initiativeBlue, active: p.hasInitiative, rules: RulesText.initiative, glyph: AnyView(InitiativeGlyph().frame(width: 18, height: 18).foregroundStyle(p.hasInitiative ? Theme.initiativeBlue : .secondary))) {
                session.dispatch(.toggleInitiative(playerIdx: idx))
            }
            Divider()
            statusRow("City's Blessing", color: Theme.cityPurple, active: p.hasCitysBlessing, rules: RulesText.citysBlessing, glyph: AnyView(CityGlyph(active: p.hasCitysBlessing).frame(width: 18, height: 18))) {
                session.dispatch(.toggleCitysBlessing(playerIdx: idx))
            }
            Divider()
            statusRow("Enduring Story", color: Theme.storyAmber, active: p.enduringStory, rules: RulesText.enduringStory, glyph: AnyView(StoryGlyph(active: p.enduringStory).frame(width: 18, height: 18))) {
                session.dispatch(.toggleEnduringStory(playerIdx: idx))
            }
            Divider()
            concedeRow.id("concede")
            if !session.isRemote {
                Divider()
                HStack(spacing: 10) { Image(systemName: "qrcode"); Text("Pair a phone").font(.system(size: 13)) }
                    .foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, rowPad).frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                .accessibilityIdentifier("menu-PairPhone")
                .onTapGesture { overlay = .qr }
            }
        }
    }

    private func statusRow(_ label: String, color: Color, active: Bool, rules: String, glyph: AnyView, toggle: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                glyph.frame(width: 18)
                Text(label).font(.system(size: 13, weight: active ? .bold : .regular)).foregroundStyle(active ? color : .secondary).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Button { rulesOpen = rulesOpen == label ? nil : label } label: {
                    Image(systemName: "info.circle").font(.system(size: 14)).foregroundStyle(rulesOpen == label ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
                if active { Circle().fill(color).frame(width: 6, height: 6) }
            }
            .padding(.horizontal, 12).padding(.vertical, rowPad)
            .contentShape(Rectangle())
            .accessibilityIdentifier("menu-\(label)")
            .onTapGesture { toggle(); overlay = nil }
            if rulesOpen == label {
                Text(rules).font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder private var concedeRow: some View {
        if p.isEliminated {
            HStack(spacing: 10) {
                Image(systemName: "person.fill.xmark"); Text("Undo Concede").font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(Theme.danger).padding(.horizontal, 12).padding(.vertical, rowPad).frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityIdentifier("menu-UndoConcede")
            .onTapGesture { session.dispatch(.undoEliminate(playerIdx: idx)); overlay = nil }
        } else if confirming {
            VStack(alignment: .leading, spacing: 6) {
                Text("Are you sure you want to quit?").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.gold)
                HStack(spacing: 6) {
                    TextField("Turn #", text: $concedeTurn).keyboardType(.numberPad).textFieldStyle(.roundedBorder).frame(width: 72)
                    Button("✓") { session.dispatch(.eliminate(playerIdx: idx)); concedeTurn = ""; overlay = nil }
                        .buttonStyle(.borderedProminent).tint(Theme.gold).controlSize(.small).accessibilityIdentifier("concedeConfirm")
                    Button("✕") { overlay = .stateMenu }.buttonStyle(.bordered).tint(Theme.gold).controlSize(.small)
                }
            }
            .padding(12).background(Theme.gold.opacity(0.12))
        } else {
            HStack(spacing: 10) {
                Image(systemName: "person.fill.xmark"); Text("Concede").font(.system(size: 13))
            }
            .foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, rowPad).frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityIdentifier("menu-Concede")
            .onTapGesture { overlay = .concedeConfirm }
        }
    }
}

/// In-panel reminder text for a status icon or tax medallion.
struct RulesTipOverlay: View {
    let title: String
    let text: String
    let onClose: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).onTapGesture(perform: onClose)
            // Long text scrolls on a seat too small for it.
            ViewThatFits(in: .vertical) {
                tip
                ScrollView(.vertical) { tip }
            }
            .frame(maxWidth: 260)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.menuBackground(scheme)).shadow(radius: 12))
            .onTapGesture(perform: onClose)
        }
        .transition(.opacity)
    }

    private var tip: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 14, weight: .bold))
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("tap to close").font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Commander snapshot for an opponent (web "commander snapshot overlay"):
/// their art as a backdrop, name and commanders (tap for the card), life,
/// counters, and the commander damage they have dealt to everyone, with your
/// own row first; other rows hop to that seat's snapshot.
struct CommanderSnapshotOverlay: View {
    @Bindable var session: GameSession
    let viewerIdx: Int
    let sourceIdx: Int
    let partner: Bool
    @Binding var overlay: SeatOverlay?
    let sizes: SeatPanel.Sizes
    @Environment(\.colorScheme) private var scheme
    @State private var art = CommanderArtLoader()
    @State private var card = CommanderArtLoader()

    private var state: GameState { session.state }
    private var src: PlayerState { state.players[sourceIdx] }
    /// This panel, so a card preview opened from it can come back to it.
    private var current: SeatOverlay { .snapshot(sourceIdx: sourceIdx, partner: partner) }
    private var shownCommander: String { partner ? (src.partner?.name ?? src.commander.name) : src.commander.name }

    /// `taken`, when given (2HG), is what that commander has dealt the
    /// viewer's team, so every commander of the other team can be watched
    /// from the chips without opening each one.
    @ViewBuilder private func commanderChip(_ name: String, active: Bool, id: String, taken: Int? = nil, select: @escaping () -> Void) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "rectangle.portrait.fill").font(.system(size: sizes.label - 2))
            Text(name).lineLimit(1)
            if let taken {
                Text("\(taken)").font(.system(size: sizes.source, weight: .heavy).monospacedDigit())
                    .foregroundStyle(taken >= 21 ? Theme.danger : taken > 0 ? Theme.commanderDamageColor(taken) : .secondary)
                    .accessibilityIdentifier("\(id)-taken")
            }
        }
        .font(.system(size: sizes.source, weight: active ? .semibold : .regular))
        .foregroundStyle(active ? Color.accentColor : .secondary)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Capsule().fill(active ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06)))
        .overlay(Capsule().strokeBorder(active ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.12)))
        .contentShape(Capsule())
        .onTapGesture(perform: select)
        .accessibilityIdentifier(id)
    }
    /// The other opponents; the viewer gets their own section underneath.
    /// In 2HG a commander does not damage its own teammate, and the viewer's
    /// teammate shares the viewer's figure, so neither is listed.
    private var dealtRows: [(idx: Int, dmg: CommanderDamage)] {
        let sides = state.isTwoHeadedGiant ? [state.players[sourceIdx].teamNumber, state.players[viewerIdx].teamNumber] : []
        return state.players.indices
            .filter { $0 != sourceIdx && $0 != viewerIdx && !sides.contains(state.players[$0].teamNumber) }
            .map { ($0, state.commanderDamage[$0, sourceIdx]) }
    }
    private func team(of idx: Int) -> [Int] {
        state.players.indices.filter { state.players[$0].teamNumber == state.players[idx].teamNumber }
    }
    /// The seats on the viewer's side whose commanders are listed in the
    /// highlighted section: both heads in 2HG, the viewer alone otherwise.
    private var viewerSeats: [Int] { state.isTwoHeadedGiant ? team(of: viewerIdx) : [viewerIdx] }
    /// Every head of the shown player's side (2HG), for the commander chips.
    private var sourceSeats: [Int] { state.isTwoHeadedGiant ? team(of: sourceIdx) : [sourceIdx] }
    /// Damage one commander has dealt to the viewer. In 2HG that is the
    /// viewer's team: the figure is summed across its heads.
    private func taken(from seat: Int, partner: Bool) -> Int {
        viewerSeats.reduce(0) { sum, target in
            let d = state.commanderDamage[target, seat]
            return sum + (partner ? d.fromPartner : d.fromCommander)
        }
    }
    /// Damage the shown commander (or partner) has dealt to the viewer.
    private var dealtToViewer: Int { taken(from: sourceIdx, partner: partner) }
    /// Damage one seat's commanders have dealt to this player. In 2HG that
    /// is this player's team: the figure is summed across its heads.
    private func dealt(by seat: Int) -> CommanderDamage {
        sourceSeats.reduce(CommanderDamage()) { sum, target in
            let d = state.commanderDamage[target, seat]
            return CommanderDamage(sum.fromCommander + d.fromCommander, sum.fromPartner + d.fromPartner)
        }
    }

    /// 2HG: what the shown commander has dealt the team looking at this
    /// panel, of 21. The row names that commander; the panel is about the
    /// other team only, so the viewer's own team is not mentioned on it.
    private var teamTakenRow: some View {
        HStack(spacing: 10) {
            Text(shownCommander).font(.system(size: sizes.source, weight: .bold)).foregroundStyle(Color.accentColor).lineLimit(1)
            Spacer(minLength: 4)
            VStack(alignment: .center, spacing: 0) {
                (Text("\(dealtToViewer)").font(.system(size: sizes.value * 1.4, weight: .black).monospacedDigit())
                    .foregroundStyle(Theme.commanderDamageColor(dealtToViewer))
                 + Text("/21").font(.system(size: sizes.label)).foregroundStyle(.secondary))
                    .accessibilityIdentifier("snapshotDealtToMe")
                Text("Dealt from").font(.system(size: sizes.label - 2)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    /// One seat on the viewer's side: its commander, and what its commanders
    /// have dealt the shown player's side. `showTaken` adds, once, what the
    /// shown commander has dealt the viewer's side.
    @ViewBuilder private func viewerRow(_ seat: Int, showTaken: Bool) -> some View {
        let me = state.players[seat]
        let out = dealt(by: seat)
        let outLethal = out.fromCommander >= 21 || out.fromPartner >= 21
        HStack(spacing: 10) {
            CommanderArt(name: me.commander.name, height: 34)
                .onTapGesture { overlay = .preview(name: me.commander.name, back: self.current) }
            Text(state.headName(seat)).font(.system(size: sizes.source, weight: .bold)).foregroundStyle(Color.accentColor).lineLimit(1)
            Spacer(minLength: 4)
            VStack(alignment: .center, spacing: 0) {
                Text(me.partner != nil ? "\(out.fromCommander)/\(out.fromPartner)" : "\(out.total)")
                    .font(.system(size: sizes.value * 1.4, weight: .black).monospacedDigit())
                    .foregroundStyle(outLethal ? Theme.danger : out.total > 0 ? Theme.dealtOrange : .secondary)
                    .accessibilityIdentifier("snapshotDealtByMe")
                // Say whom: this is what the viewer has dealt the player on this screen.
                Text("Dealt to \(src.playerName)").font(.system(size: sizes.label - 2)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            // Kept in every row (invisible after the first) so the
            // figures line up in columns.
            Group {
                Divider().frame(height: sizes.value * 1.6)
                VStack(alignment: .center, spacing: 0) {
                    Text("\(dealtToViewer)")
                        .font(.system(size: sizes.value * 1.4, weight: .black).monospacedDigit())
                        .foregroundStyle(Theme.commanderDamageColor(dealtToViewer))
                        .accessibilityIdentifier("snapshotDealtToMe")
                    Text("Dealt from").font(.system(size: sizes.label - 2)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .opacity(showTaken ? 1 : 0)
            .accessibilityHidden(!showTaken)
        }
    }

    var body: some View {
        ZStack {
            (scheme == .dark ? Color(red: 20/255, green: 12/255, blue: 4/255).opacity(0.96) : Color(red: 1, green: 248/255, blue: 240/255).opacity(0.97))
                .onTapGesture { overlay = nil }
            if let img = art.image { Color.clear.overlay(Image(uiImage: img).resizable().scaledToFill()).clipped().opacity(0.15).allowsHitTesting(false) }
            HStack(alignment: .top, spacing: 10) {
            // The stats column scrolls when the seat is too short for it
            // (side seats), instead of being clipped.
            ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 4) {
                            // 2HG: the team is one unit, whether it has two players or one.
                            (state.isTwoHeadedGiant
                             ? TeamNameText.label(src.teamNumber, players: state.players, teamNames: state.teamNames, size: sizes.source, weight: .heavy)
                             : Text(src.playerName).font(.system(size: sizes.source, weight: .heavy))).lineLimit(1)
                            if sourceSeats.contains(where: { state.players[$0].isMonarch }) { Image(systemName: "crown.fill").foregroundStyle(Theme.gold).font(.system(size: sizes.badge)) }
                            if sourceSeats.contains(where: { state.players[$0].hasInitiative }) { InitiativeGlyph().foregroundStyle(Theme.initiativeBlue).frame(width: sizes.badge, height: sizes.badge) }
                        }
                        // Each name is a chip that selects which commander the
                        // card on the right shows; the active one is tinted.
                        // In 2HG the chips cover both heads of the team, so the
                        // teammate's commander is one tap away on this screen.
                        ForEach(sourceSeats, id: \.self) { seat in
                            let head = state.players[seat]
                            let own = seat == sourceIdx
                            commanderChip(head.commander.name, active: own && !partner, id: own ? "snapshotCommander" : "snapshotCommander-\(seat)",
                                          taken: state.isTwoHeadedGiant ? taken(from: seat, partner: false) : nil) { overlay = .snapshot(sourceIdx: seat, partner: false) }
                            if let p = head.partner {
                                commanderChip(p.name, active: own && partner, id: own ? "snapshotPartner" : "snapshotPartner-\(seat)",
                                              taken: state.isTwoHeadedGiant ? taken(from: seat, partner: true) : nil) { overlay = .snapshot(sourceIdx: seat, partner: true) }
                            }
                        }
                    }
                    Spacer()
                    Text("\(src.life)").font(.system(size: sizes.value * 2, weight: .black).monospacedDigit())
                        .foregroundStyle(Theme.lifeColor(src.life, startingLife: state.startingLife) ?? .accentColor)
                        .strikethrough(src.isEliminated)
                }
                Divider()
                // The same counter glyphs the damage rows use.
                HStack(spacing: 4) {
                    CounterGlyph(kind: .poison, size: sizes.source, poison: src.poison, poisonDanger: 10)
                    Text("\(src.poison)").foregroundStyle(src.poison >= 10 ? Theme.danger : src.poison > 0 ? Theme.poisonGreen : .secondary)
                    Spacer()
                    CounterGlyph(kind: .energy, size: sizes.source)
                    Text("\(src.energy)").foregroundStyle(src.energy > 0 ? Theme.energyCyan : .secondary)
                    Spacer()
                    CounterGlyph(kind: .xp, size: sizes.source)
                    Text("\(src.experience)").foregroundStyle(src.experience > 0 ? Theme.gold : .secondary)
                    Spacer()
                    // The tax of the commander currently shown (the chips pick it).
                    CounterGlyph(kind: .tax, size: sizes.source, taxValue: partner ? src.partnerCommanderTax : src.commanderTax)
                }
                .font(.system(size: sizes.source, weight: .bold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
                if !dealtRows.isEmpty { Text("CMD DEALT").font(.system(size: sizes.label, weight: .semibold)).kerning(0.5).foregroundStyle(.tertiary) }
                ForEach(dealtRows, id: \.idx) { row in
                    let tgt = state.players[row.idx]
                    HStack(spacing: 0) {
                        CommanderArt(name: tgt.commander.name, height: 30).opacity(0.75)
                            .onTapGesture { overlay = .preview(name: tgt.commander.name, back: self.current) }
                        // Its own tap area: with the tap on the whole row, the
                        // small art button's touch margin takes taps on the name.
                        HStack(spacing: 10) {
                            Text(state.headName(row.idx)).font(.system(size: sizes.source)).foregroundStyle(.secondary).lineLimit(1)
                                .accessibilityIdentifier("snapshotRow-\(row.idx)")
                            Spacer()
                            Text(src.partner != nil ? "\(row.dmg.fromCommander)/\(row.dmg.fromPartner)" : "\(row.dmg.fromCommander)")
                                .font(.system(size: sizes.source, weight: .bold))
                                .foregroundStyle(row.dmg.fromCommander >= 21 || row.dmg.fromPartner >= 21 ? Theme.danger : .primary)
                        }
                        .padding(.leading, 10)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { overlay = .snapshot(sourceIdx: row.idx, partner: false) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 5)
                }
                Spacer(minLength: 0)
                if viewerIdx != sourceIdx {
                    let lethal = dealtToViewer >= 21
                    // 2HG: the panel is for watching what the other team's
                    // commanders have done to the team looking at it, so it
                    // shows that one figure and nothing about the viewer's side.
                    // Otherwise: both directions between the viewer and this player.
                    Group {
                        if state.isTwoHeadedGiant { teamTakenRow } else { viewerRow(viewerIdx, showTaken: true) }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.1)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor.opacity(lethal ? 0 : 0.35)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.danger.opacity(lethal ? 0.7 : 0)))
                }
            }
            }
            .frame(maxWidth: .infinity)
            // The commander's card on the right, scaled to the panel height;
            // tap it for the zoomable preview.
            ZStack {
                if let img = card.image {
                    Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: .black.opacity(0.4), radius: 6, y: 2)
                } else if card.settled {
                    CardImageUnavailable(name: shownCommander).aspectRatio(63 / 88, contentMode: .fit)
                } else {
                    RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.08)).aspectRatio(63 / 88, contentMode: .fit).overlay(ProgressView())
                }
            }
            .aspectRatio(63 / 88, contentMode: .fit)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { overlay = .preview(name: shownCommander, back: self.current) }
            .accessibilityIdentifier("snapshotCard")
            }
            .padding(10)
            .padding(.trailing, 22)
        }
        .overlay(alignment: .topTrailing) {
            Button { overlay = nil } label: { Image(systemName: "xmark").font(.system(size: sizes.source, weight: .semibold)).padding(6) }
                .buttonStyle(.plain).foregroundStyle(.secondary).padding(4)
                .accessibilityIdentifier("snapshotClose")
        }
        .task(id: "\(sourceIdx)-\(partner)") { art.load(shownCommander); card.load(shownCommander, full: true) }
        .transition(.opacity)
    }
}
