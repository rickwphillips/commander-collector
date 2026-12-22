import SwiftUI
import CommanderGameKit

/// One seat during play, the web `PlayerCard` on the iPad: header bar with
/// commander thumbnail, tax medallions, XP badge, PASS, name, status icons
/// and the `+` menu; then three columns: commander damage (collapsible), the
/// hero life, counters (collapsible). Every overlay (menu, counters focus,
/// commander snapshot, card preview, rules text, kill prompts) is rendered
/// inside this view so it faces the seat's player.
struct SeatPanel: View {
    @Bindable var session: GameSession
    let idx: Int
    let elapsedSeconds: Int
    /// Delay (s) before the backdrop reveals; nil keeps it hidden.
    let backdropDelay: Double?
    let backdropFlash: Bool
    let turnIndicatorOn: Bool
    /// The seat shares a long edge at five or six players: about half the
    /// usual width.
    var narrow = false
    @Environment(\.displayScale) private var displayScale
    /// Five and six players: both drawers start closed on every seat, leaving
    /// the life total; a rail tap opens one.
    var drawersStartClosed = false
    @Environment(GameSettingsStore.self) private var settings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.compactTable) private var compact
    private var motion: Bool { settings.animationsEnabled }

    @State private var overlay: SeatOverlay?
    /// The player's own choice for the Commander Damage drawer, once they tap its rail.
    @State private var cmdDmgChoice: Bool?
    private var cmdDmgOpen: Bool { cmdDmgChoice ?? !drawersStartClosed }
    /// The player's own choice for the Counters drawer, once they tap its rail.
    @State private var countersChoice: Bool?
    private var countersOpen: Bool { countersChoice ?? !drawersStartClosed }
    @State private var damageFlash = 0
    @State private var flashTrigger = 0
    @State private var cityBlessingVisible = false
    @State private var cityBlessingExiting = false
    @State private var concedeTurn = ""
    /// Intro: the seat sits dimmed until its turn in the reveal order, then
    /// brightens with the backdrop so each player is introduced in turn.
    @State private var introduced = false

    private var state: GameState { session.state }
    private var player: PlayerState { state.players[idx] }
    private var isActive: Bool {
        guard state.firstPlayerIdx != nil else { return false }
        if state.isTwoHeadedGiant { return state.players[state.currentPlayerIdx].teamNumber == player.teamNumber }
        return state.currentPlayerIdx == idx
    }
    private var poisonLethal: Int { state.isTwoHeadedGiant ? GameReducer.twoHeadedGiantPoisonThreshold : 10 }
    private var poisonProgress: Double { min(Double(player.poison) / Double(poisonLethal), 1) }
    private var isPoisoned: Bool { player.poison >= poisonLethal }
    private var isCmdDmgHigh: Bool { (state.commanderDamage[idx] ?? [:]).values.contains { $0.fromCommander >= 21 || $0.fromPartner >= 21 } }
    private var isWarning: Bool { player.life <= 0 || isPoisoned || isCmdDmgHigh }
    private var lifeColor: Color? { Theme.lifeColor(player.life, startingLife: state.startingLife) }
    private var threat: ThreatSource? { ThreatSource.compute(targetIdx: idx, state: state, tiebreakSource: session.lastCmdDmgSource[idx]) }
    /// Other players' enduring stories, shown as parchments on this seat.
    private var storyCommanders: [String] { state.players.indices.filter { $0 != idx && state.players[$0].enduringStory }.map { state.players[$0].commander.name } }
    private var glassActive: Bool { cityBlessingVisible || player.hasInitiative || poisonProgress >= 0.6 || storyCommanders.count >= StoryParchments.glassAt }
    private var timer: TimerTokens { TimerTokens(elapsed: isActive ? elapsedSeconds : 0, total: state.turnTimerSeconds, isActive: isActive && turnIndicatorOn) }
    private var energyGlow: Double { player.energy > 0 ? min(Double(player.energy) / 8, 1) : 0 }
    private var opponents: [Int] { state.players.indices.filter { $0 != idx } }
    private var killPrompt: GameSession.PendingKill? {
        guard let p = session.pendingKillAttribution, p.targetIdx == idx else { return nil }
        return p
    }

    var body: some View {
        GeometryReader { geo in
            let sz = Sizes(panelHeight: geo.size.height, panelWidth: geo.size.width)
            ZStack {
                Theme.panelBackground(scheme)
                if isWarning { (scheme == .dark ? Color(red: 180/255, green: 40/255, blue: 40/255).opacity(0.18) : Color(red: 220/255, green: 80/255, blue: 80/255).opacity(0.08)) }
                CommanderBackdrop(name: player.commander.name, revealDelay: backdropDelay, flash: backdropFlash)
                // Motion off fades the effects out and leaves the icons;
                // Motion on inserts them fresh, so each starts over.
                if motion {
                    if player.hasInitiative { InitiativeTorch().transition(.opacity) }
                    StoryParchments(commanders: storyCommanders)
                    PoisonOverlay(poison: player.poison, progress: poisonProgress).transition(.opacity)
                    // The scene sits behind the controls, like the web, so no
                    // flag or firework crosses a button.
                    if cityBlessingVisible { CityBlessing(exiting: cityBlessingExiting, commanders: [player.commander.name] + (player.partner.map { [$0.name] } ?? []), threat: threat).transition(.opacity) }
                }

                VStack(spacing: 0) {
                    header(sz)
                    Divider()
                    columns(sz)
                }
                .shadow(color: Theme.energyCyan.opacity(energyGlow * 0.9), radius: 4 + energyGlow * 14)
                .opacity(introduced ? 1 : 0.35)

                if player.isEliminated { EliminatedOverlay(conceded: player.isConceded, poisoned: isPoisoned).accessibilityIdentifier("s\(idx)-eliminated") }
                if overlay == .concedeConfirm {
                    Theme.gold.opacity(0.12).allowsHitTesting(false)
                    Text("CONCEDE?").font(.system(size: 22, weight: .black)).kerning(2).foregroundStyle(Theme.gold)
                        .shadow(color: .black.opacity(0.5), radius: 8, y: 2).rotationEffect(.degrees(-10)).allowsHitTesting(false)
                }
                if let killPrompt { killPromptOverlay(killPrompt, sz) }
                overlayView(sz)
            }
            .saturation(1 + poisonProgress * 0.5)
            .opacity(player.isEliminated ? 0.5 : 1)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(border)
            .animation(.easeInOut(duration: 0.3), value: isActive)
        }
        .animation(.easeInOut(duration: GameSettingsStore.motionFadeSeconds), value: motion)
        .onChange(of: player.life) { old, new in
            guard new < old else { return }
            damageFlash = old - new
            flashTrigger += 1
            Task { try? await Task.sleep(for: .seconds(1)); if flashTrigger >= 0 { damageFlash = 0 } }
        }
        .onChange(of: player.hasCitysBlessing, initial: true) { _, has in
            if has {
                cityBlessingExiting = false
                if !cityBlessingVisible && motion { SoundService.shared.playCitysBlessingIntro() }
                cityBlessingVisible = true
                SoundService.shared.setCitysBlessingActive(motion)
            } else if cityBlessingVisible {
                cityBlessingExiting = true
                if !session.blessingBoomsContinue { SoundService.shared.setCitysBlessingActive(false) }
                Task { try? await Task.sleep(for: .milliseconds(3800)); if !player.hasCitysBlessing { cityBlessingVisible = false; cityBlessingExiting = false } }
            }
        }
        .onChange(of: player.isEliminated) { _, _ in overlay = nil }
        // Phone: a modal opened from a drawer overlay hands back to that drawer
        // when it closes, instead of dropping the player back on the life row.
        .onChange(of: overlay) { old, new in
            guard compact, new == nil, let back = Self.drawerBehind(old) else { return }
            overlay = back
        }
        .task(id: backdropDelay) {
            // Only the intro sequence (first player chosen at this table) dims
            // the seats; a resume or a remote view shows everything at once.
            guard backdropFlash, motion, let delay = backdropDelay else { introduced = true; return }
            introduced = false
            try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
            withAnimation(.easeInOut(duration: CommanderBackdrop.fadeSeconds)) { introduced = true }
        }
    }

    // MARK: Header

    private func header(_ sz: Sizes) -> some View {
        HeaderLayout {
            HStack(spacing: 6) {
                CommanderArt(name: player.commander.name, height: sz.art, revealDelay: backdropDelay.map { $0 + CommanderBackdrop.fadeSeconds })
                    .onTapGesture { overlay = .preview(name: player.commander.name) }
                ForEach(taxMedallions, id: \.name) { m in
                    HStack(spacing: 2) {
                        Text("+").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                        TaxMedallion(tax: m.tax, size: 22)
                    }
                    .onTapGesture { overlay = .rules(title: "Commander tax", text: RulesText.commanderTax(name: m.name, tax: m.tax)) }
                }
                XpBadge(experience: player.experience)
                if isActive && !state.isTwoHeadedGiant && !session.isRemote {
                    PassTurnButton(title: "PASS", fontSize: sz.pass * 1.4,
                                   onNext: { session.dispatch(.passTurn) }, onPrev: { session.previousTurnFromSeat() })
                }
            }
            // Cut off with an ellipsis when long; the gear menu's Names panel
            // has them in full.
            VStack(spacing: 0) {
                Text(player.playerName).font(.system(size: sz.name, weight: .bold)).lineLimit(1)
                Text("\(player.deckName) · \(player.commander.name)\(player.partner.map { " / \($0.name)" } ?? "")")
                    .font(.system(size: sz.deck)).foregroundStyle(.secondary).lineLimit(1)
            }
            .truncationMode(.tail)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("s\(idx)-title")
            .allowsHitTesting(false)
            HStack(spacing: 6) {
                statusIcons(sz)
                if remoteConnected && !session.isRemote {
                    Image(systemName: "iphone").font(.system(size: sz.icon * 0.7)).foregroundStyle(.green).symbolEffect(.pulse)
                }
                Button { withAnimation(.easeOut(duration: 0.15)) { overlay = overlay == .stateMenu ? nil : .stateMenu } } label: {
                    Image(systemName: "plus").font(.system(size: sz.menu, weight: .semibold))
                        .rotationEffect(.degrees(overlay == .stateMenu ? 45 : 0))
                        .foregroundStyle(overlay == .stateMenu ? Color.accentColor : .secondary)
                        .frame(width: 30, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("s\(idx)-menu")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(headerBackground)
    }

    private struct Medallion { let name: String; let tax: Int }
    private var taxMedallions: [Medallion] {
        var m = [Medallion(name: player.commander.name, tax: player.commanderTax)]
        if let p = player.partner { m.append(Medallion(name: p.name, tax: player.partnerCommanderTax)) }
        return m.filter { $0.tax > 0 }
    }

    @ViewBuilder private var headerBackground: some View {
        if isActive && settings.highlightMode && turnIndicatorOn {
            if timer.isExpired {
                BlinkingFill(on: Color(hex: 0xE93535).opacity(0.25), off: .black.opacity(0.08))
            } else {
                LinearGradient(colors: [timer.color.opacity(0.3), timer.color.opacity(0.7), timer.color.opacity(0.3)], startPoint: .leading, endPoint: .trailing)
            }
        } else {
            Color.black.opacity(0.08)
        }
    }

    private func statusIcons(_ sz: Sizes) -> some View {
        HStack(spacing: 8) {
            // A shared-edge seat keeps its header for the names: a status
            // someone else holds is claimed from the + menu instead.
            let anyMonarch = !narrow && state.players.contains(where: \.isMonarch)
            let anyInitiative = !narrow && state.players.contains(where: \.hasInitiative)
            if player.isMonarch || anyMonarch {
                statusIcon(active: player.isMonarch, size: sz.icon, rules: ("Monarch", RulesText.monarch), toggle: .toggleMonarch(playerIdx: idx)) {
                    ShimmerCrown(size: sz.icon, active: player.isMonarch)
                }
            }
            if player.hasInitiative || anyInitiative {
                statusIcon(active: player.hasInitiative, size: sz.icon, rules: ("Initiative", RulesText.initiative), toggle: .toggleInitiative(playerIdx: idx)) {
                    InitiativeGlyph().foregroundStyle(player.hasInitiative ? Theme.initiativeBlue : Color.secondary.opacity(0.4))
                }
            }
            if player.hasCitysBlessing {
                statusIcon(active: true, size: sz.icon, rules: ("City's Blessing", RulesText.citysBlessing), toggle: .toggleCitysBlessing(playerIdx: idx)) {
                    CityGlyph(active: true)
                }
            }
            if player.enduringStory {
                statusIcon(active: true, size: sz.icon, rules: ("Enduring Story", RulesText.enduringStory), toggle: .toggleEnduringStory(playerIdx: idx)) {
                    StoryGlyph()
                }
            }
            // Max speed is read off the Speed counter; the flag only explains it.
            if player.hasMaxSpeed {
                MaxSpeedGlyph().frame(width: sz.icon, height: sz.icon)
                    .contentShape(Rectangle())
                    .onTapGesture { overlay = .rules(title: "Max Speed!", text: RulesText.maxSpeed) }
                    .accessibilityIdentifier("s\(idx)-status-Max Speed")
            }
        }
    }

    /// Tap shows the reminder text; hold toggles the status (take it, or give it up).
    private func statusIcon<G: View>(active: Bool, size: CGFloat, rules: (String, String), toggle: LiveGameEvent.Kind, @ViewBuilder glyph: () -> G) -> some View {
        glyph()
            .frame(width: size, height: size)
            .opacity(active ? 1 : 0.6)
            .overlay {
                // The glyph redraws every frame while it shimmers; the gestures
                // live on this still layer so a hold is never interrupted.
                HoldOrTap(onTap: { overlay = .rules(title: rules.0, text: rules.1) }, onHold: { session.dispatch(toggle) })
            }
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("s\(idx)-status-\(rules.0)")
            .accessibilityValue(active ? "on" : "off")
    }

    // MARK: Columns

    /// Web: every open drawer and the life column are `flex: 1`, so the three
    /// share the width equally and a closed drawer is a 24 pt rail.
    private func columns(_ sz: Sizes) -> some View {
        GeometryReader { geo in
            let rail: CGFloat = 24
            // Phone: the drawers never open in place (that would shove the life
            // row along the seat); a rail tap shows the drawer over the seat.
            let cmdDmgOpen = compact ? false : cmdDmgOpen
            let countersOpen = compact ? false : countersOpen
            let open = (cmdDmgOpen ? 1 : 0) + (countersOpen ? 1 : 0)
            // Whole points: in a rotated side seat a drawer at a fractional
            // offset is resampled and everything in it goes soft.
            let share = ((geo.size.width - CGFloat(2 - open) * rail) / CGFloat(open + 1)).rounded(.down)
            HStack(spacing: 0) {
                CommanderDamageColumn(session: session, targetIdx: idx, open: drawerBinding(.commanderDamage, inPlace: Binding(get: { self.cmdDmgOpen }, set: { setDrawer(.commanderDamage, open: $0) })), overlay: $overlay, glass: glassActive, threat: threat, sizes: sz)
                    .frame(width: cmdDmgOpen ? share : rail).clipped()
                Divider()
                // An exact width (less the two hairline dividers): a life row
                // that outgrew it would push the right rail off the seat.
                let life = max(0, geo.size.width - CGFloat(2 - open) * rail - CGFloat(open) * share - 2 / displayScale)
                lifeColumn(sz, width: life).frame(width: life).clipped()
                Divider()
                CountersColumn(session: session, idx: idx, open: drawerBinding(.counters, inPlace: Binding(get: { self.countersOpen }, set: { setDrawer(.counters, open: $0) })), overlay: $overlay, glass: glassActive, poisonLethal: poisonLethal, sizes: sz)
                    .frame(width: countersOpen ? share : rail).clipped()
            }
            .animation(.easeInOut(duration: 0.2), value: cmdDmgOpen)
            .animation(.easeInOut(duration: 0.2), value: countersOpen)
            .environment(\.narrowSeat, narrow && !compact)
        }
    }

    /// Opens or closes an in-place drawer. A narrow seat has room for one at a
    /// time, so opening either closes the other.
    private func setDrawer(_ drawer: SeatDrawer, open: Bool) {
        switch drawer {
        case .commanderDamage:
            cmdDmgChoice = open
            if narrow && open { countersChoice = false }
        case .counters:
            countersChoice = open
            if narrow && open { cmdDmgChoice = false }
        }
        SoundService.shared.playDrawerSlide(opening: open)
    }

    /// The drawer a closing overlay was opened from, if any.
    static func drawerBehind(_ overlay: SeatOverlay?) -> SeatOverlay? {
        switch overlay {
        case .snapshot: return .drawer(.commanderDamage)
        case .focus(.commanderDamage): return .drawer(.commanderDamage)
        case .focus(.poison), .focus(.energy), .focus(.experience), .focus(.speed), .focus(.tax): return .drawer(.counters)
        default: return nil
        }
    }

    /// The rail's binding: the in-place drawer on the iPad, the overlay on a phone.
    private func drawerBinding(_ drawer: SeatDrawer, inPlace: Binding<Bool>) -> Binding<Bool> {
        guard compact else { return inPlace }
        return Binding(get: { false }, set: { _ in withAnimation(.easeOut(duration: 0.15)) { overlay = .drawer(drawer) } })
    }

    private func lifeColumn(_ sz: Sizes, width: CGFloat) -> some View {
        // A narrow seat has about one drawer's worth less room: one step down.
        let closed = max(0, (cmdDmgOpen ? 0 : 1) + (countersOpen ? 0 : 1) - (narrow && !compact ? 1 : 0))
        let grown = closed == 0 ? sz.life : closed == 1 ? sz.life * 1.5 : sz.life * 2
        let buttonW: CGFloat = compact ? 44 : 60
        // A phone seat is short, and with a drawer open its life row is narrow:
        // the number must fit beside its buttons as well as under the header.
        let digits = CGFloat(max(2, String(player.life).count))
        let fitsWidth = (width - 2 * buttonW - 28) / (digits * 0.7)
        // iPad: the number stacks over its buttons, and both must clear the
        // header (about 54 pt) or a thin side seat cuts the buttons off.
        let fitsStack = (sz.panelHeight - 54 - 10 - 50 - 16) / 1.2
        let fitsColumn = (width - 16) / (digits * 0.7)
        let fontSize = (compact ? max(24, min(grown, sz.panelHeight * 0.42, fitsWidth)) : max(34, min(grown, fitsStack, fitsColumn))).rounded(.down)
        let lost = Theme.lostRatio(player.life, startingLife: state.startingLife)
        let lifeButton = StepperSize(buttonFont: sz.lifeBtn, buttonWidth: buttonW, buttonHeight: compact ? 48 : 50)
        let dec = StepButton(symbol: "minus", size: lifeButton, id: "s\(idx)-life-dec") { session.dispatch(.lifeChange(playerIdx: idx, delta: $0 ? -5 : -1)) }
        let inc = StepButton(symbol: "plus", size: lifeButton, id: "s\(idx)-life-inc") { session.dispatch(.lifeChange(playerIdx: idx, delta: $0 ? 5 : 1)) }
        return ZStack {
            LifeCracks(fingerprint: idx, lostRatio: lost)
            if let threat, threat.intensity > 0, motion { ThreatNames(name: threat.commanderName, intensity: threat.intensity, fingerprint: idx) }
            Group {
                if compact {
                    // Phone: `− life +` in one row.
                    HStack(spacing: 8) { dec; lifeNumber(fontSize); inc }
                } else {
                    VStack(spacing: 10) {
                        lifeNumber(fontSize)
                        HStack(spacing: 22) { dec; inc }
                    }
                }
            }
            .padding(6)
            .background(GlassBacking(active: glassActive))
            .fixedSize(horizontal: false, vertical: true)
            if damageFlash > 0 && motion { DamageSwipes(magnitude: damageFlash, trigger: flashTrigger) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private func lifeNumber(_ fontSize: CGFloat) -> some View {
        LifeNumber(value: player.life, fontSize: fontSize, color: lifeColor, damageFlash: damageFlash, energy: player.energy, poison: player.poison, poisonLethal: poisonLethal)
            .accessibilityIdentifier("s\(idx)-life")
            .accessibilityValue("\(player.life)")
            .onTapGesture { overlay = .focus(.life) }
            .overlay(alignment: .topLeading) {
                MonarchCrown(isMonarch: player.isMonarch, transferHint: session.monarchTransferRecent, size: fontSize * 0.55)
                    .offset(x: -fontSize * 0.3, y: -fontSize * 0.3)
            }
    }

    // MARK: Border

    @ViewBuilder private var border: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        if overlay == .concedeConfirm {
            shape.strokeBorder(Theme.gold, lineWidth: 3).shadow(color: Theme.gold.opacity(0.6), radius: 12)
        } else if isActive && turnIndicatorOn && !settings.highlightMode {
            if timer.isExpired {
                BlinkingStroke(shape: shape)
            } else {
                // A phone seat sits close to the screen edge: a tighter glow stays on screen.
                shape.strokeBorder(timer.color, lineWidth: 3).shadow(color: timer.color.opacity(0.53), radius: compact ? 4 : 8)
            }
        } else if isWarning {
            shape.strokeBorder(Theme.danger, lineWidth: 2)
        } else {
            shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
    }

    // MARK: Overlays

    @ViewBuilder private func overlayView(_ sz: Sizes) -> some View {
        switch overlay {
        case .none:
            EmptyView()
        case .stateMenu, .concedeConfirm:
            StateMenuOverlay(session: session, idx: idx, overlay: $overlay, concedeTurn: $concedeTurn)
                .transition(.opacity)
        case .rules(let title, let text):
            RulesTipOverlay(title: title, text: text) { overlay = nil }
        case .focus(let target):
            focusModal(target)
        case .snapshot(let src, let partner):
            CommanderSnapshotOverlay(session: session, viewerIdx: idx, sourceIdx: src, partner: partner, overlay: $overlay, sizes: sz)
        case .preview(let name, let back):
            CardPreviewOverlay(name: name) { overlay = back }
        case .qr:
            SeatQROverlay(gameId: session.clientGameId, seat: player.position, connected: remoteConnected) { overlay = nil }
        case .drawer(let drawer):
            drawerOverlay(drawer, sz)
        }
    }

    /// Phone: the drawer over the whole seat; the life row underneath stays put.
    private func drawerOverlay(_ drawer: SeatDrawer, _ sz: Sizes) -> some View {
        ZStack(alignment: .topTrailing) {
            Theme.overlayBackground(scheme).onTapGesture { overlay = nil }
            Group {
                switch drawer {
                case .commanderDamage:
                    CommanderDamageColumn(session: session, targetIdx: idx, open: .constant(true), overlay: $overlay, glass: false, threat: threat, sizes: sz, showRail: false)
                case .counters:
                    CountersColumn(session: session, idx: idx, open: .constant(true), overlay: $overlay, glass: false, poisonLethal: poisonLethal, sizes: sz, showRail: false)
                }
            }
            .padding(.trailing, 28)
            Button { overlay = nil } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.secondary)
                    .frame(width: 30, height: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("s\(idx)-drawer-close")
            .padding(2)
        }
        .transition(.opacity)
    }

    /// A phone has checked in for this seat within the last 20 s (web rule; one dropped 9 s heartbeat tolerated).
    private var remoteConnected: Bool {
        guard let ts = state.remoteCheckins?[player.position.rawValue] else { return false }
        return GameReducer.nowMillis() - ts < 20_000
    }

    @ViewBuilder private func focusModal(_ target: FocusTarget) -> some View {
        let close = { overlay = nil }
        switch target {
        case .life:
            FocusModal(title: "Life Total", value: player.life, color: lifeColor ?? .accentColor, onChange: { session.dispatch(.lifeChange(playerIdx: idx, delta: $0)) }, onClose: close)
        case .poison:
            FocusModal(title: "Poison", value: player.poison, color: isPoisoned ? Theme.danger : player.poison > 0 ? Theme.poisonGreen : .primary, onChange: { session.dispatch(.poisonChange(playerIdx: idx, delta: $0)) }, onClose: close)
        case .energy:
            FocusModal(title: "Energy", value: player.energy, color: player.energy > 0 ? Theme.energyCyan : .primary, onChange: { session.dispatch(.energyChange(playerIdx: idx, delta: $0)) }, onClose: close)
        case .experience:
            FocusModal(title: "Experience", value: player.experience, color: player.experience > 0 ? Theme.gold : .primary, onChange: { session.dispatch(.experienceChange(playerIdx: idx, delta: $0)) }, onClose: close)
        case .speed:
            FocusModal(title: player.speedLabel, value: player.speedValue, valueText: player.speedValueText, color: player.speedValue > 0 ? Theme.speedRed : .primary, onChange: { session.dispatch(.speedChange(playerIdx: idx, delta: $0)) }, onClose: close)
        case .tax(let partner):
            FocusModal(title: partner ? (player.partner?.name ?? "Partner") : "Commander Tax", value: partner ? player.partnerCommanderTax : player.commanderTax, color: .orange,
                       onChange: { session.dispatch(.commanderTaxChange(playerIdx: idx, delta: $0, isPartner: partner)) }, onClose: close)
        case .commanderDamage(let src, let partner):
            let source = state.players[src]
            let dmg = state.commanderDamage[idx, src]
            FocusModal(title: "CMD Dmg — \(partner ? (source.partner?.name ?? "") : source.commander.name)", value: partner ? dmg.fromPartner : dmg.fromCommander,
                       color: (partner ? dmg.fromPartner : dmg.fromCommander) >= 21 ? Theme.danger : .primary, disableDec: source.isEliminated,
                       onChange: { session.dispatch(.commanderDamageChange(targetIdx: idx, sourceIdx: src, isPartner: partner, delta: $0)) }, onClose: close)
        case .memberEnergy, .memberExperience, .memberSpeed, .memberTax:
            EmptyView()
        }
    }

    private func killPromptOverlay(_ kill: GameSession.PendingKill, _ sz: Sizes) -> some View {
        let poison = kill.cause == .poison
        let tint: Color = poison ? Color(hex: 0x7FFF7F) : .white
        let living = opponents.filter { !state.players[$0].isEliminated && (state.players[$0].teamNumber == nil || state.players[$0].teamNumber != player.teamNumber) }
        let title = Text(poison ? "Who poisoned \(player.playerName)?" : "Who brought \(player.playerName) to 0?")
            .font(.system(size: sz.kill, weight: .bold)).foregroundStyle(tint).multilineTextAlignment(.center)
        return ZStack {
            (poison ? Color(red: 0, green: 40/255, blue: 0).opacity(0.78) : Color.black.opacity(0.72))
            if compact {
                // A phone seat is too short for a stacked list: the names wrap
                // into rows beside each other, Skip among them.
                VStack(spacing: 6) {
                    title.lineLimit(1).minimumScaleFactor(0.7)
                    FlowLayout(spacing: 8, rowSpacing: 6) {
                        ForEach(living, id: \.self) { s in
                            Button(state.players[s].playerName) { session.attributeKill(kill, sourceIdx: s) }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(tint.opacity(0.5)))
                        }
                        Button("Skip") { session.attributeKill(kill, sourceIdx: nil) }
                            .foregroundStyle(tint.opacity(0.6)).padding(.horizontal, 12).padding(.vertical, 8)
                    }
                }
                .foregroundStyle(tint)
                .padding(8)
            } else {
                VStack(spacing: 8) {
                    title
                    ForEach(living, id: \.self) { s in
                        Button(state.players[s].playerName) { session.attributeKill(kill, sourceIdx: s) }
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(tint.opacity(0.5)))
                    }
                    Button("Skip") { session.attributeKill(kill, sourceIdx: nil) }.foregroundStyle(tint.opacity(0.5)).font(.system(size: sz.kill))
                }
                .foregroundStyle(tint)
                .padding(16)
            }
        }
        .transition(.opacity)
    }

    // MARK: Sizes

    /// Font and control sizes derived from the panel height (the web uses
    /// viewport-relative clamps).
    /// Gap between rows in the commander damage and counters drawers.
    static let drawerRowSpacing: CGFloat = 14
    /// Used when the full gap would push the rows into a scroll view.
    static let compactDrawerRowSpacing: CGFloat = 6

    struct Sizes {
        let name, deck, pass, icon, menu, art, life, lifeBtn, crown, label, source, badge, value, kill: CGFloat
        /// The short edge the sizes were derived from.
        let panelHeight: CGFloat
        let stepper: StepperSize
        /// Commander damage rows have the room for larger buttons.
        let damageStepper: StepperSize
        /// `panelWidth` is the long edge: a side seat is thin but long, and its
        /// drawers have the room of a top or bottom seat.
        init(panelHeight h: CGFloat, panelWidth w: CGFloat = 0) {
            panelHeight = h
            let k = min(max(max(h, w * 0.4) / 360, 0.75), 1.1)
            // The player name and commander line read the same in every seat:
            // the side seats are narrow, not small.
            name = 15; deck = 11.5; pass = 12 * k; icon = 22 * k; menu = 18 * k; art = 36 * k
            life = max(34, min(h * 0.28, 112)); lifeBtn = 40 * k; crown = 52 * k
            label = 13.5 * k; source = 16 * k; badge = 11.5 * k; value = 20 * k; kill = 13 * k
            stepper = StepperSize(buttonFont: 20 * k, valueFont: 20 * k, buttonWidth: 30 * k, buttonHeight: 32 * k, valueWidth: 26 * k, labelFont: 11 * k)
            damageStepper = StepperSize(buttonFont: 24 * k, valueFont: 22 * k, buttonWidth: 40 * k, buttonHeight: 38 * k, valueWidth: 30 * k, labelFont: 11 * k)
        }
    }
}

/// A seat's header: controls at each end and the names between them. The names
/// sit in the middle of the seat while they fit there, slide into the free gap
/// when one end is longer, and are cut short only when the gap is too small.
struct HeaderLayout: Layout {
    var gap: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: proposal.width ?? ideal.map(\.width).reduce(2 * gap, +), height: ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let lead = subviews[0].sizeThatFits(.unspecified), trail = subviews[2].sizeThatFits(.unspecified)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(lead))
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(trail))
        let from = bounds.minX + lead.width + gap, to = bounds.maxX - trail.width - gap
        let width = min(subviews[1].sizeThatFits(.unspecified).width, max(0, to - from))
        let x = max(from, min(bounds.midX - width / 2, to - width)).rounded()
        subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width.rounded(.up), height: bounds.height))
    }
}

/// The hero life number with its reaction stack (web `LifeTotal`): red flash on
/// a hit, blue pulse + sizzle above 5 energy, green boil at 8+ poison. A flash
/// overrides the idle animations; energy outranks poison.
struct LifeNumber: View {
    @Environment(\.motionEnabled) private var motion
    let value: Int
    let fontSize: CGFloat
    let color: Color?
    let damageFlash: Int
    let energy: Int
    let poison: Int
    let poisonLethal: Int

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: (damageFlash == 0 && energy <= 5 && poison < 8) || !motion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let energetic = damageFlash == 0 && energy > 5
            let boiling = damageFlash == 0 && !energetic && poison >= 8
            let boilAmp: Double = poison >= poisonLethal ? 5 : poison >= poisonLethal - 1 ? 3.8 : 1.5
            let sizzle = Double(min(energy - 5, 10)) * 0.2
            Text("\(value)")
                .font(.system(size: fontSize, weight: .black).monospacedDigit())
                // A frame rounded to the pixel can come up a hair short of the
                // digits: shrink them a touch then, never an ellipsis.
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(damageFlash > 0 ? Color(red: 0.9, green: 0, blue: 0) : (color ?? .accentColor))
                .shadow(color: damageFlash > 0 ? Color(red: 0.86, green: 0, blue: 0).opacity(0.9) : energetic ? Theme.energyCyan.opacity(0.6 + 0.4 * sin(t * 3)) : .clear,
                        radius: damageFlash > 0 ? 24 : energetic ? 10 + 10 * (sin(t * 3) + 1) : 0)
                .offset(x: energetic ? sizzle * sin(t * 51) : boiling ? boilAmp * 0.6 * sin(t * 2.4) : 0,
                        y: energetic ? sizzle * cos(t * 37) : boiling ? boilAmp * 0.5 * sin(t * 3.1 + 1) : 0)
                .rotationEffect(.degrees(boiling ? sin(t * 2.0) * min(boilAmp * 0.6, 2.5) * 0.4 : 0))
                .contentTransition(.numericText(value: Double(value)))
                .animation(.snappy(duration: 0.25), value: value)
                .animation(.easeOut(duration: 0.4), value: color)
                .animation(.easeOut(duration: 0.6), value: damageFlash)
        }
        .fixedSize()
    }
}

/// Header crown that shimmers while held and reads dim when another seat holds it.
struct ShimmerCrown: View {
    @Environment(\.motionEnabled) private var motion
    let size: CGFloat
    let active: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: (!active) || !motion)) { ctx in
            let g = (sin(ctx.date.timeIntervalSinceReferenceDate / 2 * 2 * .pi) + 1) / 2
            Image(systemName: "crown.fill").resizable().scaledToFit()
                .foregroundStyle(active ? Theme.gold : Color.secondary.opacity(0.4))
                .brightness(active ? 0.5 * g : 0)
                .shadow(color: active ? Theme.brightGold.opacity(0.3 + 0.7 * g) : .clear, radius: 2 + 5 * g)
        }
    }
}

struct BlinkingFill: View {

    @Environment(\.motionEnabled) private var motion
    let on: Color, off: Color
    var body: some View {
        if !motion {
            on
        } else {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                (Int(ctx.date.timeIntervalSinceReferenceDate * 4) % 2 == 0 ? on : off)
            }
        }
    }
}

struct BlinkingStroke<S: InsettableShape>: View {

    @Environment(\.motionEnabled) private var motion
    let shape: S
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let on = !motion || Int(ctx.date.timeIntervalSinceReferenceDate * 4) % 2 == 0
            shape.strokeBorder(on ? Theme.danger : .clear, lineWidth: 3).shadow(color: on ? Theme.danger.opacity(0.6) : .clear, radius: 12)
        }
    }
}
