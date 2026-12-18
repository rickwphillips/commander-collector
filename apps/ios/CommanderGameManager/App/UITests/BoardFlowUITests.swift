import XCTest

/// Drives the real app on a simulator through the whole table flow: setup
/// with Random fill, seating with the in-seat picker, roll for first, the
/// seat panel controls (life, counters, commander damage, focus modal, state
/// menu, concede), the centre zone (turns, dice, settings, log), ending a
/// game, and the Two-Headed Giant board. Uses `-demo` launches (in-memory
/// demo players, no sign-in), so nothing reaches the server.
final class BoardFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        // The table is laid out for landscape; keep the device there so the
        // screen and the app's geometry agree for synthesized touches.
        XCUIDevice.shared.orientation = .landscapeRight
    }

    private func launch(_ args: [String]) {
        app = XCUIApplication()
        app.launchArguments = args
        app.launch()
    }

    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func waitFor(_ id: String, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let e = el(id)
        XCTAssertTrue(e.waitForExistence(timeout: timeout), "\(id) did not appear", file: file, line: line)
        return e
    }

    /// Waits until `predicate` (over the element) holds.
    private func expect(_ e: XCUIElement, _ predicate: String, timeout: TimeInterval) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: e)], timeout: timeout) == .completed
    }

    /// A real finger hold: raw touches at the element's centre (element.press can
    /// be routed through accessibility activation and arrive as a tap).
    private func hold(_ e: XCUIElement, seconds: Double = 1.0) {
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: seconds)
    }

    /// Flips a switch: a tap on the row's label does nothing on iPad, so aim at the knob.
    private func flip(_ sw: XCUIElement) {
        let before = sw.value as? String
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        if (sw.value as? String) == before { sw.tap() }
    }

    private func text(containing s: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", s)).firstMatch
    }

    /// The Random switch on the setup screen; the row's switch is what toggles.
    private func turnOnRandom() {
        let sw = app.switches["randomToggle"].firstMatch
        // The setup form is a List: on a phone the row may be below the fold
        // and does not exist until the form is scrolled to it.
        XCTAssertTrue(app.navigationBars["New game"].waitForExistence(timeout: 15), "setup screen missing")
        var swipes = 0
        while !sw.waitForExistence(timeout: 1) && swipes < 8 { app.collectionViews.firstMatch.swipeUp(velocity: .slow); swipes += 1 }
        XCTAssertTrue(sw.exists, "Random toggle missing")
        if (sw.value as? String) != "1" { sw.tap() }
        if (sw.value as? String) != "1" { sw.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap() }
        XCTAssertEqual(sw.value as? String, "1", "Random did not switch on")
        // On a compact-width phone the Continue button is the form's first row;
        // scroll back up to it if the Random row was below the fold.
        var back = 0
        while !el("continueToSeating").exists && back < 8 { app.collectionViews.firstMatch.swipeDown(velocity: .slow); back += 1 }
    }

    /// The seat panel's counters report their value through the `-value` text.
    private func value(_ id: String) -> String { el("\(id)-value").label }

    /// A phone table opens with both drawers on their rails and shows no
    /// `−`/`+` in the drawers: every counter is edited in the focus modal.
    private var phone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// Opens a seat's drawer (`cmd` or `counters`) where the table starts
    /// with it closed.
    private func openDrawer(_ seat: Int, _ drawer: String) {
        guard phone else { return }
        waitFor("s\(seat)-\(drawer)-rail").tap()
        // The drawer fades in over the seat; let it settle before querying it.
        usleep(400_000)
    }

    /// Changes a drawer counter by `delta`: inline buttons on the iPad, the
    /// focus modal on a phone.
    private func step(_ id: String, _ delta: Int) {
        if phone {
            // The focus modal replaces the drawer overlay; bring the drawer back if needed.
            if !el("\(id)-value").exists { openDrawer(0, id.contains("-cmd-") ? "cmd" : "counters") }
            waitFor("\(id)-value").tap()
            waitFor("focus-value")
            for _ in 0..<abs(delta) { el(delta > 0 ? "focus-inc" : "focus-dec").tap() }
            el("focus-close").tap()
            XCTAssertFalse(el("focus-value").waitForExistence(timeout: 2))
        } else {
            for _ in 0..<abs(delta) { el(delta > 0 ? "\(id)-inc" : "\(id)-dec").tap() }
        }
    }

    // MARK: Setup → seating → roll → play

    func testRandomFillSeatingRollAndStart() {
        launch(["-demo"])
        turnOnRandom()
        waitFor("continueToSeating").tap()

        // Random fill seated every demo player; the game waits for a first player.
        waitFor("seatingHint")
        // Four of the six demo players are drawn at random.
        XCTAssertTrue(el("seat-bottom").waitForExistence(timeout: 10))
        let demoPlayers = ["Rick", "Sam", "Amy", "Jo", "Lee", "Kit"]
        XCTAssertEqual(demoPlayers.filter { text(containing: $0).waitForExistence(timeout: 2) }.count, 4)

        // The seat picker opens inside the seat card, not as a sheet: the card
        // for the top seat is rotated, so the picker's Cancel sits where the
        // rotated card puts it, and tapping it still works.
        waitFor("seat-top").tap()
        XCTAssertTrue(app.staticTexts["Top seat"].waitForExistence(timeout: 5), "seat picker did not open in the top seat")
        let cancel = el("seatPickerCancel").exists ? el("seatPickerCancel") : app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "picker Cancel missing")
        cancel.tap()
        XCTAssertFalse(app.staticTexts["Top seat"].waitForExistence(timeout: 2))

        // Roll for first: every seat rolls, and accepting the winner starts the game.
        waitFor("rollForFirst").tap()
        let accept = waitFor("acceptFirst", timeout: 20)
        XCTAssertTrue(expect(accept, "isEnabled == true", timeout: 15))
        XCTAssertTrue(text(containing: "goes first").exists)
        accept.tap()

        // Playing: turn 1, the turn button and the first seat's life number.
        waitFor("nextTurn")
        XCTAssertTrue(text(containing: "Turn 1").waitForExistence(timeout: 5))
        XCTAssertEqual(waitFor("s0-life").value as? String, "40")
    }

    func testPickFirstPlayer() {
        launch(["-demo"])
        turnOnRandom()
        waitFor("continueToSeating").tap()
        waitFor("pickFirst").tap()
        // Four of the six demo players are drawn; pick whichever is offered.
        let offered = app.buttons.matching(NSPredicate(format: "label IN %@", ["Rick", "Sam", "Amy", "Jo", "Lee", "Kit"])).firstMatch
        XCTAssertTrue(offered.waitForExistence(timeout: 5))
        offered.tap()
        // Picking who goes first starts the game straight away.
        waitFor("nextTurn")
        XCTAssertTrue(text(containing: "Turn 1").waitForExistence(timeout: 5))
    }

    // MARK: Seat panel

    func testLifeTapAndHold() {
        launch(["-demoBoard"])
        let life = waitFor("s0-life")
        XCTAssertEqual(life.value as? String, "40")
        el("s0-life-dec").tap()
        XCTAssertEqual(life.value as? String, "39")
        el("s0-life-inc").tap()
        el("s0-life-inc").tap()
        XCTAssertEqual(life.value as? String, "41")
        // Hold for ±5.
        hold(el("s0-life-dec"))
        XCTAssertTrue(expect(life, "value == '36'", timeout: 3))
    }

    func testCountersAndFocusModal() {
        launch(["-demoBoard"])
        openDrawer(0, "counters")
        waitFor("s0-poison-value")
        // A phone shows no inline buttons in the drawers.
        XCTAssertEqual(el("s0-poison-inc").exists, !phone)
        step("s0-poison", 3)
        XCTAssertEqual(value("s0-poison"), "3")
        step("s0-energy", 1)
        XCTAssertEqual(value("s0-energy"), "1")
        step("s0-xp", 2)
        XCTAssertEqual(value("s0-xp"), "2")
        step("s0-tax-false", 1)
        XCTAssertEqual(value("s0-tax-false"), "1")

        // Tap the poison value: the focus modal opens inside the panel.
        el("s0-poison-value").tap()
        let big = waitFor("focus-value")
        XCTAssertEqual(big.label, "3")
        el("focus-inc5").tap()
        XCTAssertEqual(big.label, "8")
        el("focus-dec").tap()
        XCTAssertEqual(big.label, "7")
        el("focus-close").tap()
        XCTAssertFalse(el("focus-value").waitForExistence(timeout: 2))
        XCTAssertEqual(value("s0-poison"), "7")
    }

    func testCommanderDamage() {
        launch(["-demoBoard"])
        openDrawer(0, "cmd")
        // Seat 1 (Sam / Thraximundar) hits seat 0.
        waitFor("s0-cmd-1-value")
        step("s0-cmd-1", 4)
        XCTAssertEqual(value("s0-cmd-1"), "4")
        step("s0-cmd-1", -1)
        XCTAssertEqual(value("s0-cmd-1"), "3")
        // The partner row exists for Jo (Tymna / Thrasios), seat 3.
        XCTAssertTrue(el("s0-cmd-3-partner-value").exists)
        step("s0-cmd-3-partner", 1)
        XCTAssertEqual(value("s0-cmd-3-partner"), "1")
    }

    func testCommanderSnapshot() {
        launch(["-demoBoard"])
        openDrawer(0, "cmd")
        // Tap an opponent's name in the commander damage drawer: their snapshot
        // opens in the panel, stats and dealt-damage table left, card right.
        waitFor("s0-cmd-1-name").tap()
        XCTAssertTrue(app.staticTexts["CMD DEALT"].waitForExistence(timeout: 5), "snapshot did not open")
        XCTAssertTrue(app.staticTexts["Thraximundar"].firstMatch.exists)
        sleep(3)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "commander-snapshot"; shot.lifetime = .keepAlways
        add(shot)
        // The card opens the full preview; closing it returns to the snapshot.
        waitFor("snapshotCard").tap()
        waitFor("previewClose").tap()
        XCTAssertTrue(app.staticTexts["CMD DEALT"].waitForExistence(timeout: 5), "closing the card did not return to the snapshot")
        // Jo runs Tymna / Thrasios: the partner chip swaps the shown card.
        waitFor("snapshotClose").tap()
        waitFor("s0-cmd-3-name").tap()
        waitFor("snapshotPartner").tap()
        XCTAssertTrue(app.staticTexts["CMD DEALT"].waitForExistence(timeout: 5), "partner view did not open")
        waitFor("snapshotCommander").tap()
        // Hop to another seat's snapshot from its row (Amy is seat 2), then close.
        // The row is addressed by id: "Amy" also names her seat's header.
        waitFor("snapshotRow-2").tap()
        XCTAssertTrue(app.staticTexts["Atraxa, Praetors' Voice"].firstMatch.waitForExistence(timeout: 5))
        waitFor("snapshotClose").tap()
        XCTAssertFalse(app.staticTexts["CMD DEALT"].waitForExistence(timeout: 2), "snapshot did not close")
    }

    func testStateMenuMonarchInitiativeBlessing() {
        launch(["-demoBoard"])
        waitFor("s0-menu").tap()
        waitFor("menu-Monarch").tap()
        let crown = waitFor("s0-status-Monarch")
        XCTAssertEqual(crown.value as? String, "on")
        // The demo gives Amy (seat 2) the monarchy first; it moved to Rick.
        XCTAssertEqual(el("s2-status-Monarch").value as? String, "off")

        el("s0-menu").tap()
        waitFor("menu-Initiative").tap()
        XCTAssertEqual(waitFor("s0-status-Initiative").value as? String, "on")

        el("s0-menu").tap()
        waitFor("menu-City's Blessing").tap()
        XCTAssertEqual(waitFor("s0-status-City's Blessing").value as? String, "on")

        // Tap the crown: its reminder text opens in the panel; tap again to close.
        crown.tap()
        XCTAssertTrue(app.staticTexts["Monarch"].waitForExistence(timeout: 3), "rules tip did not open")
        app.staticTexts["tap to close"].firstMatch.tap()
        XCTAssertTrue(expect(app.staticTexts["tap to close"].firstMatch, "exists == false", timeout: 3), "rules tip did not close")
        // Give the monarchy up from the menu (the header hold is checked by hand; see testTurnsDiceSettingsLog).
        el("s0-menu").tap()
        waitFor("menu-Monarch").tap()
        // With nobody monarch the header crown is not drawn at all.
        XCTAssertTrue(expect(crown, "exists == false OR value == 'off'", timeout: 3))
    }

    func testConcedeAndUndo() {
        launch(["-demoBoard"])
        waitFor("s0-menu").tap()
        waitFor("menu-Concede").tap()
        waitFor("concedeConfirm").tap()
        waitFor("s0-eliminated")
        XCTAssertTrue(app.staticTexts["CONCEDED"].waitForExistence(timeout: 3))
        el("s0-menu").tap()
        waitFor("menu-UndoConcede").tap()
        XCTAssertFalse(el("s0-eliminated").waitForExistence(timeout: 2))
    }

    func testRotatedSeatControlsWork() {
        launch(["-demoBoard"])
        // Seat 2 (Amy) is the top panel, turned 180°; seat 1 (Sam) the left, turned 90°.
        let top = waitFor("s2-life")
        el("s2-life-dec").tap()
        XCTAssertEqual(top.value as? String, "39")
        let left = waitFor("s1-life")
        let before = Int(left.value as? String ?? "") ?? 0
        el("s1-life-inc").tap()
        XCTAssertEqual(left.value as? String, "\(before + 1)")
    }

    // MARK: Centre zone

    func testTurnsDiceSettingsLog() {
        launch(["-demoBoard"])
        // The turn number advances once every seat has passed (four players).
        let turn = waitFor("turnLabel")
        XCTAssertEqual(turn.label, "Turn 1")
        for _ in 0..<4 { el("nextTurn").tap() }
        XCTAssertTrue(expect(turn, "label == 'Turn 2'", timeout: 5))
        // A hold on Next Turn steps back a turn. XCUITest's synthesized press does
        // not register as a hold on this control in the simulator (the life buttons'
        // hold does), so the step-back is covered by the reducer tests and by hand.

        waitFor("openDice").tap()
        waitFor("dice-d20").tap()
        let total = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'total'")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 8), "d20 result did not show")
        el("closeOverlay").tap()

        waitFor("openSettings").tap()
        XCTAssertTrue(app.switches["Dark"].waitForExistence(timeout: 5))
        XCTAssertTrue(el("endGame").exists)
        // Motion off freezes the effects; the board still responds.
        let motion = app.switches["motionToggle"].firstMatch
        XCTAssertTrue(motion.exists)
        flip(motion)
        XCTAssertTrue(expect(motion, "value == '0'", timeout: 3), "Motion did not switch off")
        el("closeOverlay").tap()
        el("s0-life-dec").tap()
        XCTAssertEqual(el("s0-life").value as? String, "39")
        waitFor("openSettings").tap()
        flip(app.switches["motionToggle"].firstMatch)
        el("closeOverlay").tap()

        waitFor("openLog").tap()
        XCTAssertTrue(app.navigationBars["Game log"].waitForExistence(timeout: 5))
        // Newest entries come first, so the roll is at the top.
        let rolled = text(containing: "Rolled")
        XCTAssertTrue(rolled.waitForExistence(timeout: 5), "the dice roll was not logged")
        app.buttons["Done"].tap()
    }

    func testEndGameAndDiscard() {
        launch(["-demoBoard"])
        waitFor("openSettings").tap()
        waitFor("endGame").tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'End game' AND identifier != 'endGame'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "end confirmation did not appear")
        confirm.tap()
        // The board hides the navigation bar, so look for the summary's own text.
        XCTAssertTrue(text(containing: "placements").waitForExistence(timeout: 10), "end summary did not appear")
        // The summary is a List: on a phone the player cards start below the fold.
        let finalLife = app.staticTexts["Final life"].firstMatch
        for _ in 0..<6 where !finalLife.exists { app.swipeUp() }
        XCTAssertTrue(finalLife.waitForExistence(timeout: 5), "player results did not appear")
        let discard = el("discardGame")
        for _ in 0..<6 where !discard.exists { app.swipeUp() }
        XCTAssertTrue(discard.waitForExistence(timeout: 5), "discardGame did not appear")
        discard.tap()
        app.buttons["Discard"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["New game"].waitForExistence(timeout: 10))
    }

    // MARK: Two-Headed Giant

    /// Six seats: every seat is on the table with both drawers closed, a rail
    /// tap opens commander damage against all five opponents, and the turn
    /// goes round all six before the turn number moves on.
    func testSixPlayerBoard() {
        launch(["-demoBoard", "-demoPlayers", "6"])
        waitFor("nextTurn")
        for i in 0..<6 { XCTAssertTrue(el("s\(i)-life").waitForExistence(timeout: 10), "seat \(i) is missing") }
        if !phone {
            // Closed drawers show no rows until a rail is tapped.
            XCTAssertFalse(el("s0-cmd-1-value").exists)
            XCTAssertFalse(el("s0-poison-value").exists)
            el("s0-cmd-rail").tap()
            for source in 1..<6 { XCTAssertTrue(el("s0-cmd-\(source)-value").waitForExistence(timeout: 3), "no row for opponent \(source)") }
        }
        // The demo board has already passed once, so five more passes finish the round.
        for _ in 0..<5 { el("nextTurn").tap() }
        XCTAssertTrue(text(containing: "Turn 2").waitForExistence(timeout: 5))
    }

    /// A shared-edge seat is narrow: every counter must still be inside the
    /// seat and tappable, the drawers take turns, and the last opponent's
    /// damage is reachable (by scrolling if need be).
    func testSixPlayerDrawersFitTheSeat() {
        launch(["-demoBoard", "-demoPlayers", "6"])
        waitFor("s0-life")
        el("s0-counters-rail").tap()
        for id in ["tax-false", "energy", "xp", "speed", "poison"] {
            XCTAssertTrue(waitFor("s0-\(id)-value").isHittable, "\(id) is cut off")
            if !phone {
                XCTAssertTrue(el("s0-\(id)-dec").isHittable, "\(id) minus is cut off")
                XCTAssertTrue(el("s0-\(id)-inc").isHittable, "\(id) plus is cut off")
            }
        }
        if phone { el("s0-drawer-close").tap() }
        el("s0-cmd-rail").tap()
        let last = waitFor("s0-cmd-5-value")
        if !phone { XCTAssertFalse(el("s0-poison-value").exists, "Counters should close when Commander Damage opens") }
        // Seat 0 is upright, so its rows scroll with an ordinary upward drag.
        for _ in 0..<4 where !last.isHittable {
            let from = el("s0-life").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .withOffset(CGVector(dx: waitFor("s0-cmd-rail").frame.midX - 70 - el("s0-life").frame.midX, dy: 60))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -140)))
        }
        XCTAssertTrue(last.isHittable, "the last opponent cannot be reached")
        // Both life buttons clear the edge of a short-end seat.
        XCTAssertTrue(el("s5-life-dec").isHittable)
        XCTAssertTrue(el("s5-life-inc").isHittable)
    }

    /// Long names give way to the header's controls, and the gear menu has
    /// them in full.
    func testLongNamesTruncateAndGearMenuShowsThem() {
        launch(["-demoBoard", "-demoPlayers", "6"])
        let title = waitFor("s1-title"), pass = waitFor("passTurn"), menu = el("s1-menu")
        XCTAssertGreaterThan(title.frame.width, 20)
        XCTAssertFalse(title.frame.intersects(pass.frame), "the names run under Pass")
        XCTAssertFalse(title.frame.intersects(menu.frame), "the names run under the + button")
        // Jo's deck and partner commanders are the longest (a rotated seat).
        XCTAssertFalse(waitFor("s3-title").frame.intersects(el("s3-menu").frame))
        waitFor("openSettings").tap()
        waitFor("showNames").tap()
        let jo = waitFor("names-3")
        XCTAssertTrue(jo.label.contains("Sonic Self Defense Rush"), jo.label)
        XCTAssertTrue(jo.label.contains("Tymna the Weaver / Thrasios, Triton Hero"), jo.label)
        el("closeOverlay").tap()
        XCTAssertFalse(jo.waitForExistence(timeout: 1))
    }

    /// The life row must not push the right-hand rail off a narrow seat: the
    /// rail ends where the header does (the + button plus its 8 pt margin).
    func testRailsStayInsideNarrowSeats() {
        launch(["-demoBoard", "-demoPlayers", "6"])
        waitFor("s0-life")
        for seat in 0...1 {
            let left = el("s\(seat)-cmd-rail").frame, right = el("s\(seat)-counters-rail").frame
            XCTAssertEqual(right.maxX, el("s\(seat)-menu").frame.maxX + 8, accuracy: 1, "seat \(seat)'s right rail is off the edge")
            XCTAssertEqual(el("s\(seat)-life").frame.midX, (left.midX + right.midX) / 2, accuracy: 1.5, "seat \(seat)'s life is off centre")
        }
    }

    /// The + menu on a narrow seat can always be closed, and its last row
    /// reached.
    func testPlusMenuClosesAndScrollsOnANarrowSeat() {
        launch(["-demoBoard", "-demoPlayers", "6"])
        waitFor("s0-menu").tap()
        let first = app.staticTexts["Monarch"].firstMatch, last = waitFor("menu-PairPhone")
        XCTAssertTrue(first.isHittable)
        if phone {
            el("s0-menu-close").tap()
            XCTAssertTrue(expect(first, "exists == false", timeout: 3), "the close button did not close the menu")
            waitFor("s0-menu").tap()
            let row = app.staticTexts["City's Blessing"].firstMatch
            let before = last.frame.midY
            for _ in 0..<2 { row.press(forDuration: 0.05, thenDragTo: el("nextTurn")) }
            // Either it all fitted, or dragging brought the last row up.
            XCTAssertLessThan(last.frame.maxY, app.frame.maxY - 4, "the last menu row is cut off")
            if before > app.frame.maxY - 20 { XCTAssertLessThan(last.frame.midY, before - 5, "the menu did not scroll") }
        }
        XCTAssertTrue(last.isHittable, "the last menu row cannot be reached")
        last.tap()
        XCTAssertTrue(expect(last, "exists == false", timeout: 3))
    }
    /// The value pop-up's controls all fit inside a narrow seat.
    func testValuePopupFitsANarrowSeat() {
        launch(["-demoBoard", "-demoPlayers", "6"])
        waitFor("s0-life").tap()
        checkPopupFits()
        el("focus-inc").tap()
        el("focus-close").tap()
        XCTAssertEqual(waitFor("s0-life").value as? String, "41")
        // A long commander name in the title must not widen it.
        el("s0-cmd-rail").tap()
        let kynaios = waitFor("s0-cmd-4-value")
        if !kynaios.isHittable { el("s0-cmd-3-value").press(forDuration: 0.05, thenDragTo: el("s0-menu")) }
        kynaios.tap()
        waitFor("focus-value")
        checkPopupFits()
    }

    /// Every control of seat 0's value pop-up is inside the seat.
    private func checkPopupFits() {
        let left = el("s1-menu").frame.maxX, right = el("s5-life").frame.minX
        for id in ["focus-close", "focus-dec", "focus-inc", "focus-dec5", "focus-inc5"] {
            let e = waitFor(id)
            XCTAssertTrue(e.isHittable, "\(id) is cut off")
            XCTAssertGreaterThan(e.frame.minX, left, "\(id) runs off the seat")
            XCTAssertLessThan(e.frame.maxX, right, "\(id) runs off the seat")
            XCTAssertLessThan(e.frame.maxY, app.frame.maxY, "\(id) runs off the screen")
        }
    }


    /// A rainy day or night says so on the label under the turn, and the
    /// Always Rainy switch starts and stops the rain at once.
    func testRainyDayAndNight() {
        func shot(_ name: String) {
            let a = XCTAttachment(screenshot: app.screenshot())
            a.name = name; a.lifetime = .keepAlways
            add(a)
        }
        func label(_ text: String, line: UInt = #line) {
            XCTAssertTrue(expect(waitFor("dayNightLabel"), "label == '\(text)'", timeout: 5), "expected \(text)", line: line)
        }
        func setAlwaysRainy(_ on: Bool) {
            waitFor("openSettings").tap()
            let sw = app.switches["rainToggle"].firstMatch
            XCTAssertTrue(sw.waitForExistence(timeout: 5))
            if (sw.value as? String) != (on ? "1" : "0") { flip(sw) }
            XCTAssertTrue(expect(sw, "value == '\(on ? 1 : 0)'", timeout: 3))
            shot("settings-rain-\(on)")
            el("closeOverlay").tap()
        }
        // The setting persists between launches: start from off.
        launch(["-demoBoard"])
        setAlwaysRainy(false)
        launch(["-demoBoard", "-demoRain"])
        waitFor("dayNight").tap()
        label("RAINY DAY")
        sleep(4); shot("rainy-day")
        waitFor("dayNight").tap()
        label("RAINY NIGHT")
        sleep(4); shot("rainy-night")
        setAlwaysRainy(true)
        label("RAINY NIGHT")
        setAlwaysRainy(false)
        label("NIGHT")
    }

    func testTwoHeadedGiantBoard() {
        launch(["-demo2hg"])
        waitFor("nextTurn")
        XCTAssertTrue(text(containing: "Team 1").waitForExistence(timeout: 10) || text(containing: "TEAM 1").exists)
        el("nextTurn").tap()
        XCTAssertTrue(text(containing: "Turn 2").waitForExistence(timeout: 5))
    }
}

/// Screenshots of the effects board before, during and after a Motion
/// toggle, written to `/tmp/commander-motion-shots` when that folder exists
/// (the simulator shares the Mac's filesystem); skipped otherwise. A visual
/// check, not an assertion.
final class MotionShotsUITests: XCTestCase {
    func testMotionToggleShots() throws {
        let dir = "/tmp/commander-motion-shots"
        guard FileManager.default.fileExists(atPath: dir) else { throw XCTSkip("\(dir) does not exist") }
        XCUIDevice.shared.orientation = .landscapeRight
        let app = XCUIApplication()
        app.launchArguments = ["-demoBoard", "-demoEffects"]
        app.launch()
        func shot(_ name: String) {
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
        XCTAssertTrue(app.buttons["openSettings"].firstMatch.waitForExistence(timeout: 15))
        // Motion persists between launches: start from on.
        app.buttons["openSettings"].firstMatch.tap()
        let sw = app.switches["motionToggle"].firstMatch
        XCTAssertTrue(sw.waitForExistence(timeout: 5))
        if (sw.value as? String) == "0" { sw.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap(); sleep(2) }
        app.buttons["closeOverlay"].firstMatch.tap()
        sleep(6)
        shot("1-motion-on")
        // Torch alone on Rick's seat (no blessing there) so the dungeon shows.
        app.descendants(matching: .any)["s0-menu"].firstMatch.tap()
        app.descendants(matching: .any)["menu-Initiative"].firstMatch.tap()
        sleep(5)
        shot("1b-torch-only")
        app.buttons["openSettings"].firstMatch.tap()
        XCTAssertTrue(sw.waitForExistence(timeout: 5))
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        usleep(300_000); shot("2-fading-out")
        sleep(2); shot("3-motion-off")
        XCTAssertTrue(sw.isEnabled, "switch should be enabled again after settling")
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        usleep(300_000); shot("4-fading-in")
        sleep(3); shot("5-motion-on-again")
        app.buttons["closeOverlay"].firstMatch.tap()
        sleep(1); shot("6-board")
        app.descendants(matching: .any)["s0-cmd-1-name"].firstMatch.tap()
        sleep(3); shot("7-snapshot")
    }

    func testNewDeckSheetShot() throws {
        let dir = "/tmp/commander-motion-shots"
        guard FileManager.default.fileExists(atPath: dir) else { throw XCTSkip("\(dir) does not exist") }
        XCUIDevice.shared.orientation = .landscapeRight
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        XCTAssertTrue(app.staticTexts["New game"].firstMatch.waitForExistence(timeout: 15))
        let button = app.descendants(matching: .any)["newDeck"].firstMatch
        for _ in 0..<4 where !button.exists { app.swipeUp() }
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(app.descendants(matching: .any)["deckEditorCreate"].firstMatch.waitForExistence(timeout: 5))
        app.textFields.element(boundBy: 0).tap()
        app.typeText("Atraxa")
        sleep(3)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("9-new-deck.png"))
    }
}
