import XCTest
@testable import CommanderGameKit

/// Behaviour the fixtures cannot express: anything involving the clock, and
/// the unknown-event contract when decoding a log from a newer client.
final class ReducerTests: XCTestCase {
    private func four() -> GameState {
        GameState(players: [
            PlayerState(playerId: "a", deckId: "d", playerName: "Alice", deckName: "A", commander: CommanderInfo(name: "Atraxa"), position: .bottom),
            PlayerState(playerId: "b", deckId: "d", playerName: "Bob", deckName: "B", commander: CommanderInfo(name: "Breya"), position: .left),
            PlayerState(playerId: "c", deckId: "d", playerName: "Carol", deckName: "C", commander: CommanderInfo(name: "Chulane"), position: .top),
            PlayerState(playerId: "d", deckId: "d", playerName: "Dave", deckName: "D", commander: CommanderInfo(name: "Derevi"), position: .right),
        ], firstPlayerIdx: 0)
    }

    /// A table of `count` seats from the setup code, first player in seat 0.
    private func table(_ count: Int) -> GameState {
        var s = GameSetup.seatingState(playerCount: count, startingLife: 40, turnTimerSeconds: 0, gameType: .standard)
        s.firstPlayerIdx = 0
        s.currentPlayerIdx = 0
        return s
    }

    func testSixSeatsTakeTurnsClockwiseAndCountRounds() {
        var s = table(6)
        XCTAssertEqual(s.players.map(\.position), [.bottom, .bottom2, .left, .top, .top2, .right])
        var order: [SeatPosition] = []
        for _ in 0..<6 {
            order.append(s.players[s.currentPlayerIdx].position)
            XCTAssertEqual(s.turnNumber, 1)
            s = GameReducer.applyPassTurn(s, now: 1)
        }
        XCTAssertEqual(order, [.bottom, .bottom2, .left, .top, .top2, .right])
        XCTAssertEqual(s.currentPlayerIdx, 0)
        XCTAssertEqual(s.turnNumber, 2)
        // And back again: stepping back undoes the round.
        s = GameReducer.applyPrevTurn(s, now: 1)
        XCTAssertEqual(s.players[s.currentPlayerIdx].position, .right)
        XCTAssertEqual(s.turnNumber, 1)
    }

    func testFiveSeatsSkipTheEmptySeatAndTheEliminated() {
        var s = table(5)
        XCTAssertEqual(s.players.map(\.position), [.bottom, .left, .top, .top2, .right])
        s.players[1].isEliminated = true
        var order: [SeatPosition] = []
        for _ in 0..<4 {
            order.append(s.players[s.currentPlayerIdx].position)
            s = GameReducer.applyPassTurn(s, now: 1)
        }
        XCTAssertEqual(order, [.bottom, .top, .top2, .right])
        XCTAssertEqual(s.players[s.currentPlayerIdx].position, .bottom)
        XCTAssertEqual(s.turnNumber, 2)
    }

    func testFourSeatsKeepTheirOrderInTheLargerRing() {
        var s = four()
        var order: [SeatPosition] = []
        for _ in 0..<4 {
            order.append(s.players[s.currentPlayerIdx].position)
            s = GameReducer.applyPassTurn(s, now: 1)
        }
        XCTAssertEqual(order, [.bottom, .left, .top, .right])
        XCTAssertEqual(s.turnNumber, 2)
    }

    func testPassTurnStampsTheClock() {
        let next = GameReducer.applyPassTurn(four(), now: 1_700_000_000_000)
        XCTAssertEqual(next.turnStartTime, 1_700_000_000_000)
        XCTAssertEqual(next.currentPlayerIdx, 1)
    }

    func testDefaultClockIsRecentMilliseconds() {
        let before = Date().timeIntervalSince1970 * 1000
        let next = GameReducer.applyPassTurn(four())
        XCTAssertGreaterThanOrEqual(next.turnStartTime, before.rounded(.down))
        XCTAssertLessThan(next.turnStartTime - before, 5_000)
    }

    func testUnknownEventDecodesAndIsIgnored() throws {
        let json = #"{"type":"view_open","seat":"top","ts":5,"playerIdx":2}"#.data(using: .utf8)!
        let event = try JSONDecoder().decode(LiveGameEvent.self, from: json)
        XCTAssertEqual(event.kind, .unknown(type: "view_open"))
        XCTAssertEqual(event.typeName, "view_open")
        let state = four()
        XCTAssertEqual(GameReducer.applyEvent(state, event), state)
    }

    private func event(_ kind: LiveGameEvent.Kind) -> LiveGameEvent { LiveGameEvent(seat: "host", ts: 1, kind: kind) }

    func testSpeedRunsFromNoneToMaxAndNoFurther() {
        var state = four()
        XCTAssertNil(state.players[1].speed)
        state = GameReducer.applyEvent(state, event(.speedChange(playerIdx: 1, delta: 1)))
        XCTAssertEqual(state.players[1].speed, 1)
        XCTAssertFalse(state.players[1].hasMaxSpeed)
        state = GameReducer.applyEvent(state, event(.speedChange(playerIdx: 1, delta: 5)))
        XCTAssertEqual(state.players[1].speed, 4)
        XCTAssertTrue(state.players[1].hasMaxSpeed)
        state = GameReducer.applyEvent(state, event(.speedChange(playerIdx: 1, delta: -9)))
        XCTAssertNil(state.players[1].speed)
        XCTAssertNil(state.players[0].speed)
    }

    func testEnduringStoryIsPerPlayerAndDayNightIsTheGames() {
        var state = four()
        state = GameReducer.applyEvent(state, event(.toggleEnduringStory(playerIdx: 0)))
        state = GameReducer.applyEvent(state, event(.toggleEnduringStory(playerIdx: 2)))
        XCTAssertEqual(state.players.map(\.enduringStory), [true, false, true, false])
        XCTAssertNil(state.dayNight)
        let night = GameReducer.applyEvent(state, event(.setDayNight(.night)))
        XCTAssertEqual(night.dayNight, .night)
        XCTAssertEqual(GameLog.diff(state, night).map(\.type), ["day_night"])
        XCTAssertNil(GameReducer.applyEvent(night, event(.setDayNight(nil))).dayNight)
    }

    func testNewStatusesSurviveCodingAndOldStatesStillDecode() throws {
        var state = GameReducer.applyEvent(four(), event(.speedChange(playerIdx: 3, delta: 2)))
        state = GameReducer.applyEvent(state, event(.setDayNight(.day)))
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(GameState.self, from: data), state)
        // A state saved before these fields existed has none of their keys.
        let old = try JSONEncoder().encode(four())
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("speed"))
        XCTAssertEqual(try JSONDecoder().decode(GameState.self, from: old), four())
        for kind in [LiveGameEvent.Kind.speedChange(playerIdx: 3, delta: 1), .toggleEnduringStory(playerIdx: 1), .setDayNight(.night), .setDayNight(nil)] {
            let coded = try JSONDecoder().decode(LiveGameEvent.self, from: JSONEncoder().encode(event(kind)))
            XCTAssertEqual(coded.kind, kind)
        }
    }

    func testEmptyDamageMapHasZeroRowsForEveryOtherSeat() {
        let map = CommanderDamageMap.empty(seatCount: 3)
        XCTAssertEqual(map.rows.count, 3)
        XCTAssertEqual(map[1]?.keys.sorted(), [0, 2])
        XCTAssertEqual(map[1, 2], .zero)
    }

    func testTeamNameSetAndClear() throws {
        var s = GameSetup.seatingState(playerCount: 4, startingLife: 30, turnTimerSeconds: 0, gameType: .twoHeadedGiant)
        XCTAssertFalse(Teams.hasCustomName(1, teamNames: s.teamNames))
        s = GameReducer.applyEvent(s, LiveGameEvent(seat: "host", ts: 1, kind: .setTeamName(team: 1, name: "  Goblins  ")), now: 0)
        XCTAssertEqual(Teams.name(1, teamNames: s.teamNames), "Goblins")
        XCTAssertTrue(Teams.hasCustomName(1, teamNames: s.teamNames))
        XCTAssertFalse(Teams.hasCustomName(2, teamNames: s.teamNames))
        // A blank rename is still ignored (as on the web); clearing is its own event.
        s = GameReducer.applyEvent(s, LiveGameEvent(seat: "host", ts: 2, kind: .setTeamName(team: 1, name: "   ")), now: 0)
        XCTAssertEqual(Teams.name(1, teamNames: s.teamNames), "Goblins")
        let clear = LiveGameEvent(seat: "host", ts: 3, kind: .clearTeamName(team: 1))
        let decoded = try JSONDecoder().decode(LiveGameEvent.self, from: JSONEncoder().encode(clear))
        XCTAssertEqual(decoded.typeName, "clear_team_name")
        s = GameReducer.applyEvent(s, decoded, now: 0)
        XCTAssertEqual(Teams.name(1, teamNames: s.teamNames), "Team 1")
        XCTAssertNil(s.teamNames)
    }
}
