import SwiftUI
import CommanderGameKit

/// The iPad lying flat, laid out like the web board: the left and right seats
/// run the full height of the table and are turned to face their players; the
/// top and bottom seats share the centre column with the turn tracker between
/// them. Every seat's overlays render inside that seat, so they face the
/// player too.
struct TableView: View {
    @Bindable var session: GameSession
    let onRestart: () -> Void
    let onBack: () -> Void
    @Environment(GameSettingsStore.self) private var settings
    @Environment(\.colorScheme) private var scheme
    /// Seats whose picker is open; several players can pick at once.
    @State private var seatingOpen: Set<Int> = []
    /// Phone: the seat whose picker is up as a sheet (a seat card is far too
    /// small to hold the picker form).
    @State private var sheetPickerSeat: Int?
    /// 1v1 2HG: teams whose picker (one player, two decks) is open, and the
    /// team whose picker is up as a sheet on a phone.
    @State private var teamPickerOpen: Set<Int> = []
    @State private var sheetPickerTeam: Int?
    @State private var isCompact = false
    @State private var showLog = false
    @State private var turnIndicatorOn = false
    @State private var introStarted = false
    @State private var host: TableHost?
    @State private var webHost: WebTableHost?
    /// Phone: which long edge the Dynamic Island is on right now (nil in
    /// portrait or on an iPad). The table runs to the other edges.
    @State private var islandEdge: Edge? = islandEdge()

    /// Gap between one seat's introduction and the next; the next begins
    /// while the previous art is still landing so the round keeps moving.
    private static let revealStep = 1.4
    private static let fadeSeconds = CommanderBackdrop.fadeSeconds
    /// Short edge (pt) below which the table lays out for a phone.
    static let compactShortEdge: CGFloat = 500

    private func idx(_ position: SeatPosition) -> Int? {
        session.state.players.firstIndex { $0.position == position }
    }

    var body: some View {
        GeometryReader { outer in
            // A phone is judged by its safe area; the table then ignores it,
            // keeping clear only of the island (the home indicator is hidden
            // while the board is up).
            let compact = min(outer.size.width, outer.size.height) < Self.compactShortEdge
            // The extra edge margin on a phone keeps the active seat's glow on screen.
            table
                .padding(.leading, compact ? (islandEdge == .leading ? Self.islandInset : 6) : 0)
                .padding(.trailing, compact ? (islandEdge == .trailing ? Self.islandInset : 6) : 0)
                .padding(.vertical, compact ? 4 : 0)
                .ignoresSafeArea(edges: compact ? .all : [])
                .onChange(of: compact, initial: true) { _, c in isCompact = c }
                // The board forces landscape as it appears, so the first read
                // of the island side can happen while still in portrait; the
                // size change when the rotation lands is the moment to re-read.
                // The scene reports the new orientation a little after the size
                // changes, so keep re-reading briefly until it settles.
                .task(id: outer.size) {
                    for _ in 0..<15 {
                        let edge = Self.islandEdge()
                        if edge != islandEdge { islandEdge = edge }
                        try? await Task.sleep(for: .milliseconds(200))
                    }
                }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in islandEdge = Self.islandEdge() }
        .sheet(item: $sheetPickerSeat) { i in
            SeatPickerSheet(session: session, idx: i, taken: Set(session.state.players.map(\.playerId))) { sheetPickerSeat = nil }
                .presentationDetents([.large])
        }
        .sheet(item: $sheetPickerTeam) { team in
            TeamSeatPickerSheet(session: session, teamNumber: team) { sheetPickerTeam = nil }
                .presentationDetents([.large])
        }
    }

    /// Room left for the Dynamic Island on its edge: its depth, plus a hair.
    private static let islandInset: CGFloat = 40

    @MainActor private static func islandEdge() -> Edge? {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return nil }
        switch scene.effectiveGeometry.interfaceOrientation {
        // Home indicator on the left means the island (the device's top) is on the right.
        case .landscapeLeft: return .trailing
        case .landscapeRight: return .leading
        default: return nil
        }
    }

    private var table: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let count = session.state.players.count
            // A phone lying flat: the same table, with thinner side seats
            // and a one-row centre strip so the top and bottom seats keep
            // room for a readable life total.
            let compact = min(w, h) < Self.compactShortEdge
            // Whole points only: a rotated seat placed at a fractional offset
            // is resampled and its text goes soft.
            let sideW = (compact ? min(max(w * 0.19, 150), 300) : min(max(w * 0.21, 160), 300)).rounded(.down)
            let leftW: CGFloat = count >= 3 ? (count == 3 ? min(max(w * 0.25, 200), 380).rounded(.down) : sideW) : 0
            let rightW: CGFloat = count >= 4 ? sideW : 0
            let centerH = compact ? (session.isSeating ? 124 : 68) : min(max(h * 0.18, 120), 220).rounded(.down)
            let gap: CGFloat = 4
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let elapsed = session.elapsedSeconds(now: ctx.date)
                if session.state.isTwoHeadedGiant {
                    // Web 2HG grid: one team panel along each long edge (the top
                    // team turned to face its players), the centre strip between.
                    VStack(spacing: gap) {
                        teamPanel(2, elapsed: elapsed).rotationEffect(.degrees(180))
                        CenterZoneView(session: session, showLog: $showLog, elapsedSeconds: elapsed, onRestart: onRestart, onBack: onBack)
                            .frame(maxWidth: 520).frame(height: centerH)
                        teamPanel(1, elapsed: elapsed)
                    }
                } else if count == 4, settings.pairedSeating,
                          let bottom = idx(.bottom), let left = idx(.left), let top = idx(.top), let right = idx(.right) {
                    // Two per long side: the same clockwise turn order, with the
                    // far pair turned to face its players.
                    VStack(spacing: gap) {
                        HStack(spacing: gap) {
                            pairedPanel(top, elapsed: elapsed).rotationEffect(.degrees(180))
                            pairedPanel(right, elapsed: elapsed).rotationEffect(.degrees(180))
                        }
                        CenterZoneView(session: session, showLog: $showLog, elapsedSeconds: elapsed, onRestart: onRestart, onBack: onBack)
                            .frame(maxWidth: w - 2 * sideW).frame(height: centerH)
                        HStack(spacing: gap) {
                            pairedPanel(left, elapsed: elapsed)
                            pairedPanel(bottom, elapsed: elapsed)
                        }
                    }
                } else {
                HStack(spacing: gap) {
                    if let i = idx(.left) {
                        panel(i, elapsed: elapsed, drawersClosed: count >= 5)
                            .frame(width: h, height: leftW)
                            .rotationEffect(.degrees(90))
                            .frame(width: leftW, height: h)
                    }
                    // Five and six players put a second seat on a long edge.
                    // Clockwise runs left to right along the top edge and right
                    // to left along the bottom, which fixes each seat's half.
                    VStack(spacing: gap) {
                        HStack(spacing: gap) {
                            let shared = idx(.top2) != nil
                            if let i = idx(.top) { pairedPanel(i, elapsed: elapsed, narrow: shared).rotationEffect(.degrees(180)) }
                            if let i = idx(.top2) { pairedPanel(i, elapsed: elapsed, narrow: true).rotationEffect(.degrees(180)) }
                        }
                        CenterZoneView(session: session, showLog: $showLog, elapsedSeconds: elapsed, onRestart: onRestart, onBack: onBack)
                            .frame(height: centerH)
                        HStack(spacing: gap) {
                            let shared = idx(.bottom2) != nil
                            if let i = idx(.bottom2) { pairedPanel(i, elapsed: elapsed, narrow: true) }
                            if let i = idx(.bottom) { pairedPanel(i, elapsed: elapsed, narrow: shared) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if let i = idx(.right) {
                        panel(i, elapsed: elapsed, drawersClosed: count >= 5)
                            .frame(width: h, height: rightW)
                            .rotationEffect(.degrees(-90))
                            .frame(width: rightW, height: h)
                    }
                }
                }
            }
            .padding(gap)
            .environment(\.compactTable, compact)
        }
        .background(Theme.tableBackground(scheme))
        .overlay { DayNightSky(phase: session.state.dayNight, raining: raining, lightning: lightning) }
        // An engine rev for whoever just sped up (the fastest, if several did).
        .onChange(of: session.state.players.map(\.speedValue)) { old, new in
            guard session.isPlaying, old.count == new.count else { return }
            if let top = zip(old, new).filter({ $1 > $0 }).map(\.1).max() { SoundService.shared.playEngineRev(speed: top) }
        }
        // A team's name form is open: a tap anywhere on the table closes it
        // (keeping the name, or the default if it was left empty) and goes no further.
        .overlay { if session.teamNameFormOpen { Color.clear.contentShape(Rectangle()).onTapGesture { session.closeTeamNameForm() } } }
        // A rare visitor during play. With Bugs or Motion off the view is not
        // there at all: no checks run and none are sent in. A phone's remote
        // view never has one.
        .overlay { if session.isPlaying && settings.bugsAllowed && !session.isRemote {
            BoardBug(spawnSignal: session.bugSignal) {
                BoardBug.schedule.chance(turnTimerSeconds: session.state.turnTimerSeconds, elapsedSeconds: session.elapsedSeconds(now: .now))
            }
        } }
        .preferredColorScheme(settings.darkMode ? .dark : .light)
        .environment(\.motionEnabled, settings.animationsEnabled)
        // Motion off stops every transition, once the effects have faded out.
        .transaction { t in if !settings.animationsEnabled && !settings.motionSettling { t.animation = nil } }
        .sheet(isPresented: $showLog) {
            GameLogSheet(log: session.log)
        }
        .onChange(of: session.state.firstPlayerIdx, initial: true) { _, first in
            guard first != nil, !introStarted else { return }
            introStarted = true
            if session.firstPlayerChosenThisSession {
                let total = Double(max(0, session.state.players.count - 1)) * Self.revealStep + Self.fadeSeconds
                Task { try? await Task.sleep(for: .seconds(total)); turnIndicatorOn = true }
            } else {
                turnIndicatorOn = true
            }
        }
        .onChange(of: session.highestLivingPoison, initial: true) { _, poison in
            SoundService.shared.setPoisonLevel(session.isPlaying && settings.animationsEnabled ? poison : 0)
        }
        .onChange(of: settings.soundEnabled) { _, _ in applyEffectSounds() }
        .onChange(of: session.state.dayNight) { _, _ in session.rollRain(); applyAmbience() }
        .onChange(of: raining, initial: true) { _, _ in applyAmbience() }
        .task(id: raining ? session.state.dayNight : nil) { await storm() }
        .onChange(of: session.isPlaying) { _, _ in applyAmbience() }
        // The effect sounds belong to the effects: Motion off silences them
        // with the visuals, Motion on brings them back.
        .onChange(of: settings.animationsEnabled) { _, _ in applyEffectSounds() }
        .onDisappear {
            // Leaving the board (game ended or backed out) silences its effects.
            SoundService.shared.stopAll()
            host?.end(); host = nil
            webHost?.end(); webHost = nil; WebTableHost.current = nil
            session.onStateChanged = nil
        }
        .onChange(of: session.isPlaying, initial: true) { _, playing in
            guard playing, host == nil, !session.isRemote else { return }
            // Phones with this app join over Multipeer; any phone's browser
            // joins through the table's own web server.
            let h = TableHost(gameId: session.clientGameId)
            let w = WebTableHost(gameId: session.clientGameId)
            let apply: (LiveGameEvent) -> Void = { e in session.dispatch(e.kind, seat: e.seat) }
            h.onEvent = apply
            w.onEvent = apply
            session.onStateChanged = { s, l in h.broadcast(s, log: l); w.broadcast(s, log: l) }
            host = h
            webHost = w
            WebTableHost.current = w
            h.broadcast(session.state, log: session.log)
            w.broadcast(session.state, log: session.log)
        }
        .task { await CardArtService.shared.prewarm(session.state.players.flatMap { [$0.commander.name, $0.partner?.name ?? ""] }) }
    }

    /// Re-applies the poison drone and the blessing loop to what the table is
    /// doing right now (the service silences itself while sound is off).
    private func applyEffectSounds() {
        let on = settings.soundEnabled && settings.animationsEnabled && session.isPlaying
        SoundService.shared.setPoisonLevel(on ? session.highestLivingPoison : 0)
        SoundService.shared.setCitysBlessingActive(on && session.state.players.contains { $0.hasCitysBlessing })
        applyAmbience()
    }

    @State private var lightning: Lightning?

    /// Thunder and lightning for as long as it rains: one strike as the storm
    /// cloud crosses the table, then one every so often.
    private func storm() async {
        lightning = nil
        guard raining else { return }
        var wait = 0.5
        while true {
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled { return }
            let strike = LightningStrike.all.filter { $0.clip != lightning?.strike.clip }.randomElement()!
            SoundService.shared.playThunder(strike.clip)
            lightning = Lightning(strike: strike, start: .now)
            wait = Double.random(in: 25...70)
        }
    }

    private var raining: Bool { session.isRaining(always: settings.alwaysRainy) }

    /// Crickets at night, birdsong by day, rain over either: background sound, so it follows the
    /// Sound setting alone and plays with Motion off.
    private func applyAmbience() {
        let phase = settings.soundEnabled && session.isPlaying ? session.state.dayNight : nil
        SoundService.shared.setAmbience(phase.map { $0 == .night ? "night_crickets" : SoundService.dayAmbience }, raining: raining)
    }

    /// Seat reveal delay: nil until a first player exists; 0 for every seat on
    /// a resume; otherwise the seat's ordinal in turn order × 0.9 s.
    private func backdropDelay(_ i: Int) -> Double? {
        guard let first = session.state.firstPlayerIdx, !session.state.isTwoHeadedGiant else {
            return session.state.isTwoHeadedGiant ? 0 : nil
        }
        guard session.firstPlayerChosenThisSession else { return 0 }
        let players = session.state.players
        let cw = SeatPosition.clockwise.compactMap { pos in players.firstIndex { $0.position == pos } }
        guard let start = cw.firstIndex(of: first) else { return 0 }
        let rotated = Array(cw[start...] + cw[..<start])
        return Double(rotated.firstIndex(of: i) ?? 0) * Self.revealStep
    }

    /// 2HG: both seats of a team in one panel while playing; two seating
    /// cards side by side while seating.
    @ViewBuilder
    private func teamPanel(_ team: Int, elapsed: Int) -> some View {
        if session.isSeating && session.state.isOneVsOneTwoHeadedGiant {
            teamSeatingCard(team)
        } else if session.isSeating {
            HStack(spacing: 4) {
                ForEach(session.state.players.indices.filter { session.state.players[$0].teamNumber == team }, id: \.self) { i in
                    seatingCard(i)
                }
            }
        } else {
            TeamPanel(session: session, teamNumber: team, elapsedSeconds: turnClock(elapsed, team: team), turnIndicatorOn: turnIndicatorOn,
                      backdropDelays: teamBackdropDelays(team), backdropFlash: session.firstPlayerChosenThisSession)
        }
    }

    /// 2HG seat reveals: the team going first introduces its two heads, then
    /// the other team its two, one `revealStep` apart. A resume shows all at once.
    private func teamBackdropDelays(_ team: Int) -> [Double] {
        guard session.firstPlayerChosenThisSession, let first = session.state.firstPlayerIdx else { return [0, 0] }
        let lead: Double = session.state.players[first].teamNumber == team ? 0 : 2
        return [lead * Self.revealStep, (lead + 1) * Self.revealStep]
    }

    /// The turn clock as one seat sees it. The table ticks once a second, but
    /// only the seat whose turn it is shows the time: every other seat is
    /// handed a constant, so the tick does not re-evaluate it.
    private func turnClock(_ elapsed: Int, seat i: Int) -> Int {
        let state = session.state
        guard state.firstPlayerIdx != nil, state.players.indices.contains(state.currentPlayerIdx) else { return 0 }
        if state.isTwoHeadedGiant { return turnClock(elapsed, team: state.players[i].teamNumber) }
        return state.currentPlayerIdx == i ? elapsed : 0
    }

    /// The same for a Two-Headed Giant team panel.
    private func turnClock(_ elapsed: Int, team: Int?) -> Int {
        let state = session.state
        guard state.firstPlayerIdx != nil, state.players.indices.contains(state.currentPlayerIdx) else { return 0 }
        return state.players[state.currentPlayerIdx].teamNumber == team ? elapsed : 0
    }

    /// A seat sharing a long edge with another: each takes half of it.
    private func pairedPanel(_ i: Int, elapsed: Int, narrow: Bool = false) -> some View {
        panel(i, elapsed: elapsed, narrow: narrow, drawersClosed: session.state.players.count >= 5).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func panel(_ i: Int, elapsed: Int, narrow: Bool = false, drawersClosed: Bool = false) -> some View {
        if session.isSeating {
            seatingCard(i)
        } else {
            SeatPanel(session: session, idx: i, elapsedSeconds: turnClock(elapsed, seat: i), backdropDelay: backdropDelay(i),
                      backdropFlash: session.firstPlayerChosenThisSession, turnIndicatorOn: turnIndicatorOn, narrow: narrow, drawersStartClosed: drawersClosed)
        }
    }
}

extension TableView {
    /// 1v1 2HG: one seating card for the whole team, with its picker (one
    /// player, two decks) rendered inside it so it faces that player.
    @ViewBuilder
    fileprivate func teamSeatingCard(_ team: Int) -> some View {
        ZStack {
            TeamSeatingPanel(members: session.state.players.filter { $0.teamNumber == team }, teamNumber: team) {
                if isCompact { sheetPickerTeam = team } else { teamPickerOpen.insert(team) }
            }
            if teamPickerOpen.contains(team) {
                TeamSeatPickerSheet(session: session, teamNumber: team) { teamPickerOpen.remove(team) }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: teamPickerOpen.contains(team))
    }

    /// A seating card with its picker rendered inside it, so the picker turns
    /// with the seat and faces the player who opened it.
    @ViewBuilder
    fileprivate func seatingCard(_ i: Int) -> some View {
        ZStack {
            SeatingPanel(player: session.state.players[i], teamNumber: session.state.players[i].teamNumber) {
                if isCompact { sheetPickerSeat = i } else { seatingOpen.insert(i) }
            }
            if seatingOpen.contains(i) {
                SeatPickerSheet(session: session, idx: i, taken: Set(session.state.players.map(\.playerId))) { seatingOpen.remove(i) }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: seatingOpen.contains(i))
    }
}

extension Int: @retroactive Identifiable {
    public var id: Int { self }
}

/// A seat before the game starts (web `SeatingCard`): dashed border, the
/// position label, then either "Tap to choose player & deck" or the chosen
/// player, deck and commander with "Tap to edit".
struct SeatingPanel: View {
    let player: PlayerState
    let teamNumber: Int?
    let onTap: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var filled: Bool { GameSetup.isSeatFilled(player) }

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 4) {
                    Text(player.position.label.uppercased()).font(.system(size: 12, weight: .bold)).kerning(1).foregroundStyle(.secondary)
                    if filled {
                        Text(player.playerName).font(.system(size: 24, weight: .bold))
                        Text(player.deckName).font(.headline)
                        Text(player.partner.map { "\(player.commander.name) / \($0.name)" } ?? player.commander.name)
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("Tap to edit").font(.caption).foregroundStyle(.tertiary).padding(.top, 2)
                    } else {
                        Text("Tap to choose player & deck").font(.system(size: 18, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .multilineTextAlignment(.center)
                if let teamNumber {
                    Text("TEAM \(teamNumber)").font(.system(size: 10, weight: .bold)).kerning(0.5).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4).fill(teamNumber == 1 ? Color.accentColor : .purple))
                        .padding(6)
                }
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(filled ? Color.accentColor.opacity(0.08) : Theme.panelBackground(scheme)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6])).foregroundStyle(filled ? Color.accentColor : Color.primary.opacity(0.2)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("seat-\(player.position.rawValue)")
    }
}

/// 1v1 2HG seating card for a whole team: its one player and their two decks.
struct TeamSeatingPanel: View {
    let members: [PlayerState]
    let teamNumber: Int
    let onTap: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var filled: Bool { !members.isEmpty && members.allSatisfy(GameSetup.isSeatFilled) }
    private var teamColor: Color { teamNumber == 1 ? .accentColor : .purple }

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 6) {
                    if filled {
                        Text(members[0].playerName).font(.system(size: 28, weight: .bold))
                        HStack(alignment: .top, spacing: 24) {
                            ForEach(Array(members.enumerated()), id: \.offset) { _, p in
                                VStack(spacing: 2) {
                                    Text(p.deckName).font(.headline)
                                    Text(p.partner.map { "\(p.commander.name) / \($0.name)" } ?? p.commander.name)
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        Text("Tap to edit").font(.caption).foregroundStyle(.tertiary).padding(.top, 2)
                    } else {
                        Text("Tap to choose a player and two decks").font(.system(size: 18, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .multilineTextAlignment(.center)
                Text("TEAM \(teamNumber)").font(.system(size: 10, weight: .bold)).kerning(0.5).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(teamColor))
                    .padding(6)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(filled ? teamColor.opacity(0.08) : Theme.panelBackground(scheme)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6])).foregroundStyle(filled ? teamColor : Color.primary.opacity(0.2)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("team-\(teamNumber)")
    }
}
