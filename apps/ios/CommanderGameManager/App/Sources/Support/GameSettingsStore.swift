import Foundation
import Observation
import CommanderAPI

/// Highlight mode, sound and the turn timer default, mirrored from the web's
/// game-settings endpoint. Stored locally so the board works offline; a change
/// here posts to the server and the next sign-in pulls the merged values.
@Observable
@MainActor
final class GameSettingsStore {
    var highlightMode: Bool { didSet { save() } }
    var soundEnabled: Bool { didSet { save(); SoundService.shared.enabled = soundEnabled } }
    var turnTimerEnabled: Bool { didSet { save() } }
    var turnTimerSeconds: Int { didSet { save() } }
    /// The web's Dark toggle; the board forces its own scheme so the table
    /// reads the same in any room light.
    var darkMode: Bool { didSet { save() } }
    /// Local only: turn every board animation off (still frames, no transitions).
    var animationsEnabled: Bool { didSet { save() } }
    /// Local only: whether the board bug may visit. It also needs Motion on.
    var bugsEnabled: Bool { didSet { save() } }
    /// Local only: every day and night is a rainy one, not just the odd one.
    var alwaysRainy: Bool { didSet { save() } }
    /// Local only: a four-player free-for-all seats two players along each
    /// long edge (as Two-Headed Giant does) instead of one on every side.
    var pairedSeating: Bool { didSet { save() } }
    /// Bugs are checked for and sent in only while both switches are on.
    var bugsAllowed: Bool { bugsEnabled && animationsEnabled }
    /// True while the effects fade out (Motion off) or come back in (Motion
    /// on); the switch is held until the board has fully settled either way.
    private(set) var motionSettling = false
    private var settleTask: Task<Void, Never>?
    /// How long the effects take to fade out or to re-enter.
    static let motionFadeSeconds = 1.0

    func setAnimations(_ on: Bool) {
        guard on != animationsEnabled else { return }
        animationsEnabled = on
        motionSettling = true
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(Self.motionFadeSeconds * 1000) + 250))
            guard !Task.isCancelled else { return }
            self?.motionSettling = false
        }
    }
    /// Persisted per player on the web (`cmdDmgShowPlayer:<id>`); one switch
    /// per seat here too.
    var showPlayerNamesInCmdDamage: Set<String> { didSet { save() } }

    private let defaults = UserDefaults.standard
    private var loaded = false

    init() {
        highlightMode = defaults.object(forKey: "settings.highlight") as? Bool ?? true
        soundEnabled = defaults.object(forKey: "settings.sound") as? Bool ?? true
        turnTimerEnabled = defaults.object(forKey: "settings.timerEnabled") as? Bool ?? true
        turnTimerSeconds = defaults.object(forKey: "settings.timerSeconds") as? Int ?? 300
        darkMode = defaults.object(forKey: "settings.dark") as? Bool ?? true
        animationsEnabled = defaults.object(forKey: "settings.motion") as? Bool ?? true
        bugsEnabled = defaults.object(forKey: "settings.bugs") as? Bool ?? true
        alwaysRainy = defaults.bool(forKey: "settings.alwaysRainy")
        pairedSeating = defaults.bool(forKey: "settings.pairedSeating")
        showPlayerNamesInCmdDamage = Set(defaults.stringArray(forKey: "settings.cmdShowPlayer") ?? [])
        loaded = true
        SoundService.shared.enabled = soundEnabled
    }

    private func save() {
        guard loaded else { return }
        defaults.set(highlightMode, forKey: "settings.highlight")
        defaults.set(soundEnabled, forKey: "settings.sound")
        defaults.set(turnTimerEnabled, forKey: "settings.timerEnabled")
        defaults.set(turnTimerSeconds, forKey: "settings.timerSeconds")
        defaults.set(darkMode, forKey: "settings.dark")
        defaults.set(animationsEnabled, forKey: "settings.motion")
        defaults.set(bugsEnabled, forKey: "settings.bugs")
        defaults.set(alwaysRainy, forKey: "settings.alwaysRainy")
        defaults.set(pairedSeating, forKey: "settings.pairedSeating")
        defaults.set(Array(showPlayerNamesInCmdDamage), forKey: "settings.cmdShowPlayer")
    }

    /// Pull the server's copy (sign-in and refresh only).
    func pull(using client: Client) async {
        guard let response = try? await client.getGameSettings(), case .ok(let ok) = response,
              let s = try? ok.body.json else { return }
        highlightMode = s.highlightMode
        soundEnabled = s.soundEnabled
        turnTimerEnabled = s.turnTimerEnabled
        turnTimerSeconds = s.turnTimerSeconds
    }

    /// Push a change; failures are ignored (the local copy is authoritative at the table).
    func push(using client: Client) {
        let body = Components.Schemas.GameSettingsInput(
            soundEnabled: soundEnabled, highlightMode: highlightMode,
            turnTimerEnabled: turnTimerEnabled, turnTimerSeconds: turnTimerSeconds)
        Task { _ = try? await client.updateGameSettings(body: .json(body)) }
    }

    func toggleShowPlayerName(_ playerId: String) {
        if showPlayerNamesInCmdDamage.contains(playerId) { showPlayerNamesInCmdDamage.remove(playerId) } else { showPlayerNamesInCmdDamage.insert(playerId) }
    }
}
