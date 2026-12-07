import XCTest

/// Walk-through tests (#719, docs/testing/test-plan.md): they drive the app the way a person does, on the
/// Simulator or a paired iPhone, and keep a screenshot of each step in the result bundle. Ported from AmritBani's
/// (#714) where the feature is the same. They use the app's debug launch aids, so they run against the Debug build.
final class WalkThroughTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        // Upright, whichever way the phone lies on the desk: in the first device run (Dec 6) the app opened on its
        // side and turned upright mid-test.
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        app?.terminate()            // nothing left playing on the Mac or the phone
    }

    // MARK: Helpers

    /// Launches past onboarding from a clean slate, silent, with any extra launch arguments (TestAids.base). Upright
    /// unless asked otherwise, set at each launch: whether an orientation set once holds against the phone's own sensor
    /// for a whole test isn't known (the device run review, nit 7).
    private func launch(_ arguments: [String] = [], orientation: UIDeviceOrientation = .portrait) {
        XCUIDevice.shared.orientation = orientation
        app = XCUIApplication()
        app.launchArguments = TestAids.base + arguments
        app.launch()
    }

    private func keep(_ name: String) { keep(app, name) }

    private func waitUntilGone(_ query: XCUIElementQuery, timeout: TimeInterval) -> Bool {
        let gone = expectation(for: NSPredicate(format: "count == 0"), evaluatedWith: query)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    private func waitFor(_ element: XCUIElement, _ format: String, timeout: TimeInterval = 10) -> Bool {
        let met = expectation(for: NSPredicate(format: format), evaluatedWith: element)
        return XCTWaiter().wait(for: [met], timeout: timeout) == .completed
    }

    private var homeButton: XCUIElement { app.navigationBars.buttons["Home"] }

    /// Scrolls the screen up until the element is built and in view: a list builds its rows only as they come
    /// on screen.
    @discardableResult
    private func scrollTo(_ element: XCUIElement, swipes: Int = 8) -> Bool {
        for _ in 0..<swipes where !(element.exists && element.isHittable) { app.swipeUp() }
        return element.exists
    }

    /// Back to the top of a list.
    private func scrollToTop(swipes: Int = 8) {
        for _ in 0..<swipes { app.swipeDown() }
    }

    /// A button in a confirmation dialog, by its words, leaving out the button on the screen with the same words.
    private func dialogButton(_ label: String, not identifier: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", label, identifier)).firstMatch
    }

    // MARK: 1. Follow (#717, from AmritBani #712)

    /// Follow on lights the sentence being read; off lights nothing, and stays so; on again lights the sentence being
    /// read and brings it back into view after the page was moved away from it. "Lit" is checked both ways: by the
    /// lit block's trait and by the drawn tint in the screenshot (test code review S6).
    func testFollowOffStopsTheHighlight() throws {
        launch(["-selectedTheme", "parchment", "-SVPlay", "11", "-SVSeek", "60"] + TestAids.localAudio)
        let follow = app.buttons["player.follow"]
        XCTAssertTrue(follow.waitForExistence(timeout: 20), "the player shows Follow")
        if (follow.value as? String) == "Off" { follow.tap() }
        let lit = app.litBlocks.firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 30), "a sentence is lit while chapter XI plays")
        let before = litUnit(lit)
        XCTAssertTrue(before?.hasPrefix("11.") == true, "the lit unit is in chapter XI, not: \(before ?? "-")")
        XCTAssertTrue(sawTint(tries: 12), "with Follow on, the highlight is drawn (the method sees it)")
        keep("1 Follow on")

        follow.tap()
        XCTAssertEqual(follow.value as? String, "Off")
        XCTAssertTrue(waitUntilGone(app.litBlocks, timeout: 5), "with Follow off, nothing is lit")
        // It stays off, for three seconds of play, by the trait and by the pixels.
        for _ in 0..<6 {
            XCTAssertEqual(app.litBlocks.count, 0, "nothing is lit again while Follow is off")
            XCTAssertFalse(hasTint(in: app.screenshot()), "no highlight is drawn while Follow is off")
            usleep(500_000)
        }
        keep("2 Follow off")

        // Move the page on, away from the sentence being read (it's near the chapter's top at 1:00), so Follow on
        // has something to do.
        for _ in 0..<5 { app.swipeUp() }
        if let before { XCTAssertFalse(unitLink(before).isHittable, "the page has moved away from \(before)") }
        keep("3 Moved away")

        follow.tap()
        XCTAssertTrue(lit.waitForExistence(timeout: 10), "with Follow on again, a sentence is lit")
        // The sentence being read can move on while this looks, so it's read again each time.
        let deadline = Date().addingTimeInterval(8)
        var inView = false
        var now = "-"
        while Date() < deadline && !inView {
            now = litUnit(app.litBlocks.firstMatch) ?? "-"
            inView = unitLink(now).exists && unitLink(now).isHittable
            if !inView { usleep(300_000) }
        }
        XCTAssertTrue(inView, "turning Follow on brings the sentence being read (\(now)) into view")
        keep("4 Follow on again")
    }

    /// The unit a lit block is reading, from its debug value "lit <unit>".
    private func litUnit(_ block: XCUIElement) -> String? {
        guard block.exists, let value = block.value as? String, value.hasPrefix("lit ") else { return nil }
        return String(value.dropFirst(4))
    }

    /// A sentence's own link in the reader: each sentence links to itself (ReaderLogic.unitURL), and the link's
    /// identifier is that address.
    private func unitLink(_ unit: String) -> XCUIElement {
        app.links["shirdivani-unit://unit?id=\(unit)"]
    }

    /// Parchment's highlight, highlightColor (0.943, 0.762, 0.476), in 0 to 255.
    private let parchmentHighlight = (r: 240, g: 194, b: 121)

    /// Whether the reading area (between the top bar and the player) shows the highlight: a filled box of its color
    /// at least 20 points wide and 8 tall.
    private func hasTint(in shot: XCUIScreenshot) -> Bool {
        let top = app.navigationBars.firstMatch.frame.maxY
        let bottom = app.descendants(matching: .any)["player.bar"].frame.minY
        let area = CGRect(x: 0, y: top, width: app.windows.firstMatch.frame.width, height: max(0, bottom - top))
        return hasBox(of: parchmentHighlight, in: area, of: shot, wide: 20, tall: 8)
    }

    private func sawTint(tries: Int) -> Bool {
        for _ in 0..<tries {
            if hasTint(in: app.screenshot()) { return true }
            usleep(250_000)
        }
        return false
    }

    // MARK: 2. Leaving Home with search open (#718, from AmritBani)

    /// With search open on Home, going anywhere but a result and then home again leaves search closed, with no
    /// keyboard. iOS turned search back on, empty, after the house, when the keyboard was still up as the screen
    /// changed (search review finding 1). The way off Home is Today's parayan, the first row under the photograph on
    /// a fresh install. On an iPhone with the keyboard up the top bar is hidden, the search field sits on the keyboard,
    /// and the field's bar takes taps above its glass, which XCUITest's isHittable doesn't know: on a 393-by-852-point
    /// Simulator, unscrolled, the row's top quarter (y 449, 19 points above the glass) opened nothing, and taps up to
    /// y 444 did (Dec 7). So Home is first scrolled to bring the row near the top, clear of the field, as a person
    /// scrolls to a row.
    func testSearchClosesWhenLeavingHome() throws {
        launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20), "Home has the search field")
        let parayan = app.buttons["home.parayan"]
        XCTAssertTrue(parayan.waitForExistence(timeout: 10), "Home has Today's parayan")
        // A slow drag, held at its end so the list doesn't coast, from just above the row (the page between the
        // book's name and the row), until the row is just under the top bar.
        let distance = parayan.frame.minY - (app.navigationBars.firstMatch.frame.maxY + 16)
        if distance > 0 {
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.windows.firstMatch.frame.midX, dy: parayan.frame.minY - 8))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        search.tap()
        XCTAssertTrue(waitForFocus(search, true), "search opens")
        keep("1 Search open")
        XCTAssertTrue(parayan.isHittable, "Today's parayan can be reached while searching")
        // On an iPhone, where the field sits on the keyboard below the row, the whole row is well above it: a tap 29
        // points above the field's frame opened nothing, and one 34 points above opened the row (Dec 7).
        if search.frame.minY > app.windows.firstMatch.frame.midY {
            XCTAssertLessThan(parayan.frame.maxY, search.frame.minY - 44,
                              "Today's parayan \(parayan.frame) is clear of the search field \(search.frame)")
        }
        parayan.tap()
        XCTAssertTrue(homeButton.waitForExistence(timeout: 10), "the parayan screen opened")
        homeButton.tap()
        XCTAssertTrue(app.buttons["home.parayan"].waitForExistence(timeout: 10), "back home")
        // Over three seconds, not once: iOS turned search back on a moment after the house (test code review nit).
        for _ in 0..<15 {
            XCTAssertFalse(hasFocus(app.searchFields.firstMatch), "after the parayan screen and the house, search stays closed")
            usleep(200_000)
        }
        keep("2 Home after the house")
    }

    private func hasFocus(_ element: XCUIElement) -> Bool {
        (element.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }

    private func waitForFocus(_ element: XCUIElement, _ focused: Bool) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if hasFocus(element) == focused { return true }
            usleep(200_000)
        }
        return false
    }

    // MARK: 3. Search (#718)

    /// "Shama snake" finds the four units of chapter XXIII's snake-bite story (spec 3.1), and 23.32 opens the
    /// chapter there, marked. The block's debug value says so. The pixels show the marked tint behind the sentence
    /// (phone test T20: the underline alone was hard to find). Simulator only: typing drops letters on iOS 27 devices
    /// (Apple FB24932647).
    func testSearchFindsShamaSnake() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Typing on an iOS 27 device drops letters (FB24932647).")
        #endif
        launch(["-selectedTheme", "parchment"])
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20), "Home has the search field")
        field.tap()
        field.typeText("Shama snake")
        let result = app.buttons["search.result.23.32"]
        XCTAssertTrue(result.waitForExistence(timeout: 15), "23.32 is found")
        for id in ["23.2", "23.26", "23.47"] {
            XCTAssertTrue(app.buttons["search.result.\(id)"].exists, "\(id) is found too")
        }
        keep("1 Results")
        result.tap()
        XCTAssertTrue(app.navigationBars["Chapter XXIII"].waitForExistence(timeout: 10), "the result opens chapter XXIII")
        let marked = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'reader.block' AND value == 'marked 23.32'")).firstMatch
        XCTAssertTrue(marked.waitForExistence(timeout: 10), "23.32 is marked")
        // The sentence's own link, not its paragraph, which can be in view by a corner (test code review S6).
        XCTAssertTrue(unitLink("23.32").waitForExistence(timeout: 5) && unitLink("23.32").isHittable, "the marked sentence is in view")
        sleep(1)                                    // the opening scroll lands
        let sentence = app.clearPart(of: unitLink("23.32").frame)
        XCTAssertTrue(hasBox(of: parchmentMarked, in: sentence, of: app.screenshot(), wide: 20, tall: 8),
                      "the marked sentence has the marked tint behind it, in \(sentence.integral)")
        keep("2 Chapter XXIII at 23.32")
    }

    /// Parchment's marked tint, markedColor (0.899, 0.847, 0.775), in 0 to 255.
    private let parchmentMarked = (r: 229, g: 216, b: 198)

    /// A unit opened marked (from search or Favorites) lands well inside the reading area (phone test T20). Its first
    /// line is 15% to 50% of the way down the area between the top bar and the player. It's also two lines or more above
    /// the player. Before the fix most landed a line or two under the top bar, 5% to 22% down. 23.32 is mid-paragraph.
    /// 26.60 is deep in chapter XXVI's 922-word paragraph. 23.26 is a heading. 23.2 is the summary, just under the
    /// chapter's title: the page can't scroll it lower than that (12% on the iPad), so it needs only to be a line or
    /// more below the top bar. Each is checked at the default text size and at AX-XL.
    ///
    /// Then, at AX-XL, the cases from the first device run (Dec 6) and its review. 23.32 opened on its side and turned
    /// upright: the app opened that way on the phone, turned two seconds after the landing, and 23.32 ended 6,500 points
    /// down. 23.32 turned on its side and back upright 0.6 seconds apart: a second turn during a landing was dropped
    /// (review finding 1). 26.60 with its first scroll by the estimate ("-SVLandByEstimate"), so the check must land it
    /// (finding 3; on a 393-point iPhone the estimate alone leaves it 5% down). And 23.32 scrolled away by the reader,
    /// then turned and back: it must stay where the reader left it, above the top bar, not be brought back (finding 3).
    /// Where each landed is kept as a list, on a failure too.
    func testMarkedUnitLandsInView() throws {
        // Measured first and checked after, so the list is kept on a failure too: a failed check stops the test, and
        // a Swift defer doesn't run then.
        var landed: [(label: String, unit: String, share: CGFloat, below: CGFloat, room: CGFloat, line: CGFloat)] = []
        // A heading's or summary's first line below its block's top: the block's 6-point padding, and a heading's own 6
        // more (ChapterView.blockView and content).
        let textTop: [String: CGFloat] = ["23.26": 12, "23.2": 6]
        let large = ("AX-XL", UIContentSizeCategory.accessibilityExtraLarge)
        // Opens the unit marked at a text size, waits for the opening scroll, takes the case's step, and notes where
        // its first line is.
        func land(_ unit: String, size: (name: String, category: UIContentSizeCategory), _ route: LandingRoute = .upright) {
            let line = readerLine(size.category)
            launch(["-selectedTheme", "parchment", "-UIPreferredContentSizeCategoryName", size.category.rawValue, "-SVOpen", "favorite:\(unit)"]
                   + (route == .byEstimate ? ["-SVLandByEstimate", "YES"] : []),
                   orientation: route == .turnedUpright ? .landscapeLeft : .portrait)
            let block = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == 'reader.block' AND value == %@", "marked \(unit)")).firstMatch
            XCTAssertTrue(block.waitForExistence(timeout: 20), "\(unit) is marked")
            sleep(2)                                // the opening scroll lands
            switch route {
            case .turnedUpright:
                keep("\(size.name) \(unit) on its side")
                XCUIDevice.shared.orientation = .portrait
                sleep(2)                            // the turn ends and the page settles
            case .turnedAndBack:
                XCUIDevice.shared.orientation = .landscapeLeft
                usleep(600_000)                     // while the first turn's landing is under way
                XCUIDevice.shared.orientation = .portrait
                sleep(2)
            case .upright, .byEstimate:
                break
            }
            // A sentence by its own link, whose frame starts at its first line. A heading or summary by its block.
            let link = unitLink(unit)
            let first = link.exists ? link.frame.minY : block.frame.minY + (textTop[unit] ?? 0)
            let top = app.navigationBars.firstMatch.frame.maxY
            let bottom = app.descendants(matching: .any)["player.bar"].frame.minY
            let share = (first - top) / max(1, bottom - top)
            let name = "\(size.name) \(unit)\(route.rawValue)"
            landed.append(("\(name): first line at y \(Int(first)), \(Int(first - top)) points below the top bar "
                           + "(\(Int(share * 100))% of the reading area, \(Int(top)) to \(Int(bottom))), line \(Int(line)), "
                           + "block \(Int(block.frame.height)) points tall", unit, share, first - top, bottom - first, line))
            keep(name)
            app.terminate()
        }
        for size in [("default", UIContentSizeCategory.large), large] {
            for unit in ["23.32", "26.60", "23.26", "23.2"] { land(unit, size: size) }
        }
        land("23.32", size: large, .turnedUpright)
        land("23.32", size: large, .turnedAndBack)
        land("26.60", size: large, .byEstimate)

        // Scrolled by the reader, then turned and back.
        launch(["-selectedTheme", "parchment", "-UIPreferredContentSizeCategoryName", large.1.rawValue, "-SVOpen", "favorite:23.32"])
        XCTAssertTrue(unitLink("23.32").waitForExistence(timeout: 20), "23.32 is there")
        sleep(2)
        let landedAt = unitLink("23.32").frame.minY
        app.swipeUp()
        app.swipeUp()
        sleep(1)
        let top = app.navigationBars.firstMatch.frame.maxY
        let swiped = unitLink("23.32").frame.minY
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        let after = unitLink("23.32").frame.minY
        let scrolled = "AX-XL 23.32, scrolled, turned and back: first line at y \(Int(landedAt)) on opening, \(Int(swiped)) after "
            + "two swipes up, \(Int(after)) after the turns (the top bar ends at \(Int(top)))"
        keep("AX-XL 23.32, scrolled, turned and back")
        app.terminate()

        keepList(landed.map(\.label) + [scrolled], "Where the marked unit landed")
        for unit in landed {
            if unit.unit == "23.2" {
                XCTAssertGreaterThanOrEqual(unit.below, unit.line, "\(unit.label): its first line is a line or more below the top bar")
            } else {
                XCTAssertTrue((0.15...0.5).contains(unit.share), "\(unit.label): its first line is 15% to 50% down the reading area")
            }
            XCTAssertGreaterThanOrEqual(unit.room, 3 * unit.line, "\(unit.label): its first line is two lines or more above the player")
        }
        XCTAssertLessThan(swiped, top, "\(scrolled): the swipes moved 23.32 above the top bar")
        XCTAssertLessThan(after, top, "\(scrolled): the page stays where the reader left it, not brought back to 23.32")
    }

    /// How testMarkedUnitLandsInView opens a unit, and what it does before measuring. The raw value names the case in
    /// the list.
    private enum LandingRoute: String {
        case upright = ""
        case turnedUpright = ", turned upright"
        case turnedAndBack = ", turned and back 0.6 s apart"
        case byEstimate = ", first scroll by the estimate"
    }

    /// Play on a marked sentence's screen plays from that sentence (step 9 review finding 3), and the mark ends (phone
    /// test T20). While the sentence is lit, it shows the highlight that means "being read" and not the marked tint.
    /// The lit look hides a mark, though. A build whose mark never ended passed the lit checks alone (marked sentence
    /// review, finding 1). So Follow is then turned off, which draws nothing lit. No block may be marked then, and the
    /// sentence may have no tint. The lit unit is read before the pause: the sentence lasts about 3 seconds.
    func testPlayEndsTheMark() throws {
        launch(["-selectedTheme", "parchment", "-SVOpen", "favorite:23.32"] + TestAids.localAudio)
        let marked = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'reader.block' AND value BEGINSWITH 'marked '"))
        XCTAssertTrue(marked.firstMatch.waitForExistence(timeout: 20), "23.32 opens marked")
        sleep(1)                                    // the opening scroll lands
        XCTAssertTrue(hasBox(of: parchmentMarked, in: app.clearPart(of: unitLink("23.32").frame), of: app.screenshot(), wide: 20, tall: 8),
                      "before Play, the sentence has the marked tint")
        keep("1 Marked")
        app.buttons["player.play"].tap()
        let lit = app.litBlocks.firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 30), "Play lights a sentence")
        let first = litUnit(lit)
        app.buttons["player.play"].tap()            // pause
        XCTAssertEqual(first, "23.32", "Play started from the marked sentence")
        sleep(1)
        var shot = app.screenshot()
        var sentence = app.clearPart(of: unitLink("23.32").frame)
        XCTAssertTrue(hasBox(of: parchmentHighlight, in: sentence, of: shot, wide: 20, tall: 8), "lit, the sentence shows the highlight")
        XCTAssertFalse(hasBox(of: parchmentMarked, in: sentence, of: shot, wide: 20, tall: 8), "lit, it shows no marked tint")
        keep("2 Playing from it, paused")

        let follow = app.buttons["player.follow"]
        XCTAssertEqual(follow.value as? String, "On", "Follow starts on")
        follow.tap()
        XCTAssertTrue(waitUntilGone(app.litBlocks, timeout: 5), "with Follow off, nothing is lit")
        sleep(1)
        XCTAssertEqual(marked.count, 0, "the mark ended when the play started")
        shot = app.screenshot()
        sentence = app.clearPart(of: unitLink("23.32").frame)
        XCTAssertFalse(hasBox(of: parchmentMarked, in: sentence, of: shot, wide: 20, tall: 8), "the sentence has no marked tint")
        keep("3 Follow off, no mark")
    }

    /// A line of the reader's sentences at a text size. The text is 20 points on an iPhone at the default size. It grows
    /// as the body style grows (ContentView's dynamicTypeScale), up to 48 (ReaderLogic.maxFontSize). It's the serif
    /// design with 0.2 em between lines (ChapterView.flowing).
    private func readerLine(_ category: UIContentSizeCategory) -> CGFloat {
        let scale = UIFontMetrics(forTextStyle: .body)
            .scaledValue(for: 16, compatibleWith: UITraitCollection(preferredContentSizeCategory: category)) / 16
        let base: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 24 : 20
        let size = min(48, base * scale)
        let serif = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) }
        return (serif ?? UIFont.systemFont(ofSize: size)).lineHeight + 0.2 * size
    }

    // MARK: 4. Parayan (#684)

    /// A saptah started on a fixed today (a Thursday) shows Day 1 with Chapters I to VI, on the parayan screen and
    /// on Home.
    func testSaptahStartsOnDayOne() throws {
        launch(["-SVToday", "2026-12-03", "-SVOpen", "parayan"])
        let start = app.buttons["parayan.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "the parayan screen offers Start")
        XCTAssertTrue(app.buttons["parayan.schedule.saptah"].isSelected, "Saptah is chosen first")
        keep("1 Choosing")
        start.tap()
        XCTAssertTrue(app.staticTexts["Today: Day 1 · Thursday, Dec 3"].waitForExistence(timeout: 10),
                      "today is Day 1, on its date")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Day 1 of 7'")).firstMatch.exists
                      || app.otherElements.containing(NSPredicate(format: "label CONTAINS 'Day 1 of 7'")).firstMatch.exists,
                      "the heading says Day 1 of 7")
        for key in ["1", "2", "3", "4", "5", "6"] {
            XCTAssertTrue(app.buttons["parayan.today.\(key)"].exists, "chapter \(key) is one of today's readings")
        }
        XCTAssertFalse(app.buttons["parayan.today.7"].exists, "chapter VII is tomorrow's")
        keep("2 Day 1")
        let day1 = app.descendants(matching: .any)["parayan.day.1"]
        XCTAssertTrue(scrollTo(day1), "the days are listed")
        XCTAssertTrue(day1.label.contains("Chapters I to VI"), "Day 1 reads Chapters I to VI, not: \(day1.label)")
        keep("3 The days")
        homeButton.tap()
        let row = app.buttons["home.parayan"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("Chapters I to VI") && row.label.contains("Day 1 of 7"),
                      "Home's row shows today's readings, not: \(row.label)")
        keep("4 Home")
    }

    /// Mark read moves today to Day 2 and offers Mark Day 1 unread; Mark unread brings Day 1 back. Each asks first.
    func testMarkReadThenUnread() throws {
        launch(["-SVToday", "2026-12-03", "-SVParayan", "saptah:2026-12-03:0", "-SVOpen", "parayan"])
        let markRead = app.buttons["parayan.markRead"]
        XCTAssertTrue(markRead.waitForExistence(timeout: 20), "today offers Mark read")
        markRead.tap()
        let confirmRead = dialogButton("Mark read", not: "parayan.markRead")
        XCTAssertTrue(confirmRead.waitForExistence(timeout: 5), "Mark read asks first")
        keep("1 Mark read asks")
        confirmRead.tap()
        XCTAssertTrue(app.buttons["parayan.today.7"].waitForExistence(timeout: 10), "today is Day 2, from chapter VII")
        let day1 = app.descendants(matching: .any)["parayan.day.1"]
        XCTAssertTrue(scrollTo(day1), "the days are listed")
        XCTAssertEqual(day1.value as? String, "Read", "Day 1 is read")
        let unread = app.buttons["parayan.unread"]
        XCTAssertTrue(scrollTo(unread) && unread.label.contains("Mark Day 1 unread"), "Day 1 can be marked unread")
        keep("2 Day 1 read")

        unread.tap()
        let confirmUnread = dialogButton("Mark unread", not: "parayan.unread")
        XCTAssertTrue(confirmUnread.waitForExistence(timeout: 5), "Mark unread asks first")
        confirmUnread.tap()
        XCTAssertTrue(waitFor(day1, "value != 'Read'"), "Day 1 isn't read")
        XCTAssertFalse(app.buttons["parayan.unread"].exists, "no day is read, so nothing to mark unread")
        keep("3 Day 1 again")
        scrollToTop()
        XCTAssertTrue(app.buttons["parayan.today.1"].waitForExistence(timeout: 10), "today is Day 1 again")
    }

    // MARK: 5. Random passage (#684)

    /// With a fixed seed the random passage opens the same paragraph each time and reads only that paragraph (spec
    /// 3.6; Nikhil, Dec 6). Run 1 starts at the paragraph's first sentence and is paused there. Run 2 starts near the
    /// paragraph's end ("-SVPassageNearEnd", so the test doesn't wait through its 71 seconds for this seed). Paused
    /// and played again, it still stops by itself, at the end of the paragraph's last sentence (11:38 for this seed;
    /// random passage review, should-fix 2), which stays lit, with nothing after it lit and the page still on it; the
    /// play is paused, not ended, so Previous and Next stay on. A tap on that sentence reads it again and stops there
    /// again (should-fix 1). Play then carries on past the paragraph. Continue doesn't move in either run.
    func testRandomPassageWithASeed() throws {
        let seed = ["-SVSeed", "719", "-SVPlace", "11.20"]

        // Run 1: where it starts, and the paragraph's sentences (each sentence of the page is a link to itself).
        launch(seed + TestAids.localAudio)
        var continueRow = app.buttons["home.continue"]
        XCTAssertTrue(continueRow.waitForExistence(timeout: 20), "Home shows Continue")
        let before = continueRow.label
        app.buttons["home.random"].tap()
        var lit = app.litBlocks.firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 30), "the random passage plays with a sentence lit")
        app.buttons["player.play"].tap()            // pause
        let chapter = app.navigationBars.firstMatch.identifier
        let first = try XCTUnwrap(litUnit(lit), "a sentence is lit")
        let paragraph = lit.links.allElementsBoundByIndex.compactMap { link in
            link.identifier.components(separatedBy: "id=").last
        }
        XCTAssertEqual(paragraph.first, first, "it starts at its paragraph's first sentence")
        XCTAssertGreaterThan(paragraph.count, 1, "a paragraph of several sentences: \(paragraph)")
        let last = try XCTUnwrap(paragraph.last)
        keep("Run 1: \(chapter) \(first), the paragraph \(first) to \(last)")
        homeButton.tap()
        XCTAssertTrue(continueRow.waitForExistence(timeout: 10), "back home")
        XCTAssertEqual(continueRow.label, before, "a random passage leaves Continue where it was")
        app.terminate()

        // Run 2: the same passage, from 8 seconds before its stop.
        launch(seed + ["-SVPassageNearEnd", "8"] + TestAids.localAudio)
        continueRow = app.buttons["home.continue"]
        XCTAssertTrue(continueRow.waitForExistence(timeout: 20), "Home shows Continue")
        app.buttons["home.random"].tap()
        lit = app.litBlocks.firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 30), "the random passage plays with a sentence lit")
        let play = app.buttons["player.play"]
        XCTAssertEqual(play.label, "Pause", "it's playing")
        XCTAssertEqual(app.navigationBars.firstMatch.identifier, chapter, "the same seed opens the same chapter")
        let near = try XCTUnwrap(litUnit(lit), "a sentence is lit")
        // The aid is there and worked: the play started late in the same paragraph, not at its first sentence.
        XCTAssertTrue(paragraph.contains(near) && near != first, "the play starts near the paragraph's end, not at \(near)")
        keep("Run 2: near the end, \(near)")
        // Paused and played again inside the paragraph, it keeps its stop.
        play.tap()
        XCTAssertTrue(waitFor(play, "label == 'Play'", timeout: 5), "paused")
        play.tap()
        XCTAssertTrue(waitFor(play, "label == 'Pause'", timeout: 5), "playing again")

        // The position shows where it rests: 698.29 seconds, just before the stop at 698.34, so an early stop fails.
        let position = app.sliders["Position"]
        XCTAssertTrue(waitFor(play, "label == 'Play'", timeout: 30), "the passage stops by itself")
        XCTAssertEqual(litUnit(app.litBlocks.firstMatch), last, "it stops at the end of its paragraph's last sentence, still lit")
        XCTAssertEqual(position.value as? String, "11:38", "it stops at the paragraph's end, not before")
        keep("Run 2: stopped at \(last)")
        // It stays stopped there: nothing after the paragraph lights and the page stays on it.
        sleep(3)
        XCTAssertEqual(play.label, "Play", "still stopped")
        XCTAssertEqual(app.litBlocks.count, 1, "one block lit")
        XCTAssertEqual(litUnit(app.litBlocks.firstMatch), last, "nothing after the paragraph is lit")
        XCTAssertEqual(app.navigationBars.firstMatch.identifier, chapter, "the page stays in the chapter")
        XCTAssertTrue(unitLink(last).isHittable, "the paragraph's last sentence is still on the screen")
        XCTAssertTrue(app.buttons["player.next"].isEnabled, "paused, not ended: the player still has the chapter")

        // A tap on the paragraph's last sentence reads it again (15.6 seconds) and stops at the same place.
        unitLink(last).tap()
        XCTAssertTrue(waitFor(play, "label == 'Pause'", timeout: 10), "the tapped sentence plays")
        XCTAssertTrue(waitFor(play, "label == 'Play'", timeout: 30), "and stops again by itself")
        XCTAssertEqual(litUnit(app.litBlocks.firstMatch), last, "at the end of the same sentence")
        XCTAssertEqual(position.value as? String, "11:38", "at the paragraph's end")
        keep("Run 2: read again, stopped at \(last)")

        // Play carries on from the next paragraph, as any play.
        play.tap()
        let deadline = Date().addingTimeInterval(15)
        var now = last
        while Date() < deadline && paragraph.contains(now) {
            usleep(300_000)
            now = litUnit(app.litBlocks.firstMatch) ?? now
        }
        XCTAssertFalse(paragraph.contains(now), "Play carries on past the paragraph, to \(now)")
        if play.label == "Pause" { play.tap() }
        keep("Run 2: carried on to \(now)")
        homeButton.tap()
        XCTAssertTrue(continueRow.waitForExistence(timeout: 10), "back home")
        XCTAssertEqual(continueRow.label, before, "the passage and the play after it leave Continue where it was")
    }

    // MARK: 6. Favorites (#685)

    /// Touch and hold a paragraph, keep its first sentence under Favorites, and it shows in Favorites.
    func testFavoriteFromAParagraph() throws {
        launch(["-SVOpen", "chapter:11"])
        // A paragraph of several sentences, in view: a long block.
        let blocks = app.descendants(matching: .any).matching(identifier: "reader.block")
        XCTAssertTrue(blocks.firstMatch.waitForExistence(timeout: 20), "chapter XI opens")
        sleep(1)
        guard let paragraph = blocks.allElementsBoundByIndex.first(where: { $0.label.count > 200 && $0.isHittable }) else {
            return XCTFail("no long paragraph in view")
        }
        // On its first sentence: the paragraph runs on behind the player, and a press at its middle reached the
        // player's Voice button on the iPad (Dec 5).
        let firstSentence = paragraph.links.firstMatch
        firstSentence.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 1.2)
        let favoritesItem = app.collectionViews.buttons["Favorites"]
        XCTAssertTrue(favoritesItem.waitForExistence(timeout: 5), "the menu offers Favorites")
        keep("1 Menu")
        favoritesItem.tap()
        // The paragraph's sentences are listed by their first words. Each sentence of the page is a link (tap to
        // play), so the paragraph's first link is its first sentence; the menu's item for it starts the same way.
        let sentence = firstSentence.label
        let start = sentence.split(separator: " ").prefix(4).joined(separator: " ")
        let first = app.collectionViews.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), "the menu lists the first sentence, \(start)")
        keep("2 Sentences")
        first.tap()
        app.navigationBars.buttons["Favorites"].tap()
        let row = app.buttons["favorites.row"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the sentence is in Favorites")
        XCTAssertEqual(app.buttons.matching(identifier: "favorites.row").count, 1, "one favorite")
        XCTAssertTrue(row.label.contains("Chapter XI"), "it's from chapter XI, not: \(row.label)")
        XCTAssertTrue(row.label.contains(start), "it's the sentence chosen (\(sentence)), not: \(row.label)")
        keep("3 Favorites")
    }

    // MARK: 7. Highlight each word (#716)

    /// With Settings' Highlight each word on, a word is lit inside the lit sentence; off, the sentence stays lit
    /// with no word. The word is invisible to VoiceOver, so the screenshot decides: a lit word is a filled box of
    /// the theme's bar color at least 6 points wide and 8 points tall. The margin bar is 4 points wide and the
    /// underline about 1 point tall, so neither counts.
    func testHighlightEachWordOff() throws {
        launch(["-selectedTheme", "parchment", "-SVPlay", "11", "-SVSeek", "60"] + TestAids.localAudio)
        let lit = app.litBlocks.firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 30), "a sentence is lit while chapter XI plays")
        XCTAssertTrue(sawLitWord(tries: 30), "with Highlight each word on, a word is lit (the method sees one)")
        keep("1 Word lit")

        app.navigationBars.buttons["Settings"].tap()
        let toggle = app.switches["settings.highlightWords"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "Settings has Highlight each word")
        XCTAssertEqual(toggle.value as? String, "1", "it's on by default")
        let knob = toggle.switches.firstMatch
        (knob.exists ? knob : toggle).coordinate(withNormalizedOffset: CGVector(dx: knob.exists ? 0.5 : 0.95, dy: 0.5)).tap()
        XCTAssertTrue(waitFor(toggle, "value == '0'"), "Highlight each word is off")
        keep("2 Settings")
        app.navigationBars.buttons["Chapter XI"].tap()

        XCTAssertTrue(lit.waitForExistence(timeout: 10), "the sentence is still lit")
        XCTAssertFalse(sawLitWord(tries: 12), "with Highlight each word off, no word is lit")
        keep("3 Sentence lit, no word")
    }

    /// Parchment's bar color, highlightBarColor (0.62, 0.37, 0.05), in 0 to 255.
    private let parchmentBar = (r: 158, g: 94, b: 13)

    /// Whether any of `tries` screenshots, a quarter second apart, shows a lit word in the lit sentence's blocks.
    private func sawLitWord(tries: Int) -> Bool {
        for _ in 0..<tries {
            let shot = app.screenshot()
            // Only the part of each block in the clear reading area: a tall paragraph's frame runs on under the
            // player, whose Play button is the accent, within 16 of the bar color in Parchment since Dec 5 (#719).
            let frames = app.litBlocks.allElementsBoundByIndex.map { app.clearPart(of: $0.frame) }.filter { !$0.isNull }
            if frames.contains(where: { hasWordBox($0, in: shot) }) { return true }
            usleep(250_000)
        }
        return false
    }

    /// A filled box of the bar color in the frame, leaving out its first 10 points (the margin bar): at least 6 points
    /// wide and 8 tall.
    private func hasWordBox(_ frame: CGRect, in shot: XCUIScreenshot) -> Bool {
        let inner = CGRect(x: frame.minX + 10, y: frame.minY, width: max(0, frame.width - 10), height: frame.height)
        return hasBox(of: parchmentBar, in: inner, of: shot, wide: 6, tall: 8)
    }

    /// A filled box of a color (within 16 a channel) in a frame of the screenshot: rows with at least `wide` points
    /// of the color, at least `tall` points of them in a row.
    private func hasBox(of color: (r: Int, g: Int, b: Int), in frame: CGRect, of shot: XCUIScreenshot, wide: CGFloat, tall: CGFloat) -> Bool {
        guard let crop = Pixels(frame, in: shot) else { return false }
        let minWide = Int(wide * crop.scale), minTall = Int(tall * crop.scale)
        var run = 0
        for y in 0..<crop.height {
            var count = 0
            for x in 0..<crop.width {
                let i = (y * crop.width + x) * 4
                if abs(Int(crop.rgba[i]) - color.r) <= 16 && abs(Int(crop.rgba[i + 1]) - color.g) <= 16
                    && abs(Int(crop.rgba[i + 2]) - color.b) <= 16 { count += 1 }
            }
            run = count >= minWide ? run + 1 : 0
            if run >= minTall { return true }
        }
        return false
    }

    // MARK: 8. The pixel contrast check, both ways

    /// The screenshot's pixels overrule Apple's contrast audit (AuditRules.contrastOnScreen), so the method is
    /// checked against text at known contrasts that stay put: a debug-only screen in fixed colors
    /// ("-SVOpen contrastCheck", ContrastCheckView). Each must measure within 0.3 of its number: a known pass
    /// (10.78:1), a known failure (2.86:1), a row read as one whose faint line decides (2.86:1), and a wide button whose
    /// short word decides, not the page at its card's corners (4.59:1) (test code review B1 and S3). Downloads' Download
    /// button was the known failure until the accents were deepened (#719), so it's now checked as the app's own text,
    /// in Parchment, with a voice's name: both must pass.
    func testPixelContrastMethod() throws {
        launch(["-SVOpen", "contrastCheck"])
        let wide = app.buttons["check.wide"]
        XCTAssertTrue(wide.waitForExistence(timeout: 20), "the contrast check screen opened")
        sleep(1)
        var shot = app.screenshot()
        let known: [(String, XCUIElement, Double)] = [
            ("known pass", app.staticTexts["check.pass"], 10.78),
            ("known failure", app.staticTexts["check.fail"], 2.86),
            ("a row read as one", app.descendants(matching: .any)["check.row"], 2.86),
            ("a wide button", wide, 4.59),
        ]
        func number(_ ratio: Double?) -> String { ratio.map { String(format: "%.2f", $0) } ?? "-" }
        var measured: [String] = []
        for (name, element, expected) in known {
            let ratio = app.contrastOnScreen(of: element, in: shot)
            measured.append("\(name): \(number(ratio)):1, expected \(number(expected)):1")
            XCTAssertEqual(ratio ?? 0, expected, accuracy: 0.3, "\(name) measures as it's drawn")
        }
        keep("Contrast check")
        app.terminate()

        launch(["-selectedTheme", "parchment", "-SVOpen", "downloads"])
        let download = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Download '")).firstMatch
        XCTAssertTrue(download.waitForExistence(timeout: 20), "Downloads lists the voices")
        sleep(1)
        let name = app.staticTexts["Avani Pandya"].firstMatch
        shot = app.screenshot()
        let pass = app.contrastOnScreen(of: name, in: shot)
        let accent = app.contrastOnScreen(of: download, in: shot)
        measured += ["\"\(name.label)\" in Parchment's Downloads: \(number(pass)):1",
                     "\"\(download.label)\" in Parchment's Downloads: \(number(accent)):1"]
        keep("Parchment Downloads")
        keepList(measured, "Measured")
        XCTAssertGreaterThanOrEqual(pass ?? 0, 4.5, "a voice's name passes")
        XCTAssertGreaterThanOrEqual(accent ?? 0, 4.5, "the accent on the card passes")
    }

    // MARK: 9. Family voices (#694)

    /// Add a family voice from a file, the whole path after the recognizer (no Simulator has SpeechTranscriber):
    /// Avani Pandya's chapter XI copy stands in for a family recording and its Mac transcript for what the recognizer
    /// heard (TestAids.familyAids). From chapter XI's voice list, Add a family voice; a name; Choose a recording. Ready
    /// says how many sentences light (the Mac transcript times all 102 units, as the committed timing does). The voice
    /// is chosen as the timing ends, and after Done it plays from the phone with a sentence lit, by the trait and the
    /// drawn highlight. Paused, the
    /// place is kept: after the app is closed and opened again it still has her voice, and Continue plays from the same
    /// sentence. With another voice chosen, Continue plays from that sentence too: by unit, since her seconds mean
    /// nothing in another recording (spec 3.4).
    func testFamilyVoiceFromAFile() throws {
        guard !TestAids.familyAids.isEmpty else { throw XCTSkip("Needs the Simulator and data/raw (TestAids.familyAids).") }
        launch(TestAids.familyAids + ["-selectedTheme", "parchment", "-SVOpen", "voiceSheet:11"] + TestAids.localAudio)
        XCTAssertTrue(app.navigationBars["Voice"].waitForExistence(timeout: 20), "the voice list opens over chapter XI")
        // The sheet's own list, not the chapter behind its upper half.
        let add = app.buttons["voices.addFamily"]
        for _ in 0..<4 where !(add.exists && add.isHittable) { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(add.isHittable, "the list ends with Add a family voice")
        keep("1 The voice list")
        add.tap()
        XCTAssertTrue(app.navigationBars["Add a family voice"].waitForExistence(timeout: 10), "Add a family voice opens")
        let field = app.textFields["family.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["family.choose"].isEnabled, "nothing to choose before a name")
        field.tap()
        field.typeText("Avani")
        keep("2 Who is reading")
        app.buttons["family.choose"].tap()
        let result = app.staticTexts["family.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 60), "the recording is brought in, saved and timed")
        XCTAssertEqual(result.label, "Ready. 102 of 102 sentences will be highlighted as Avani reads.")
        keep("3 Ready")
        app.buttons["family.done"].tap()

        let voice = app.buttons["player.voice"]
        XCTAssertTrue(waitFor(voice, "value == 'Avani'"), "the new voice is chosen, not: \(voice.value ?? "-")")
        app.buttons["player.play"].tap()
        let lit = app.litBlocks.firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 30), "her recording plays with a sentence lit")
        XCTAssertTrue(sawTint(tries: 12), "the highlight is drawn")
        sleep(3)                                    // a few sentences in
        app.buttons["player.play"].tap()            // pause: the place is written
        XCTAssertTrue(waitFor(app.buttons["player.play"], "label == 'Play'", timeout: 5), "paused")
        let place = try XCTUnwrap(litUnit(app.litBlocks.firstMatch), "a sentence is lit when paused")
        XCTAssertTrue(place.hasPrefix("11."), "in chapter XI, not \(place)")
        keep("4 Playing in her voice, paused at \(place)")
        app.terminate()

        // Opened again, without the clean slate: her voice and the place are kept.
        relaunch(TestAids.familyAids + ["-selectedTheme", "parchment"] + TestAids.localAudio)
        let continueRow = app.buttons["home.continue"]
        XCTAssertTrue(continueRow.waitForExistence(timeout: 20), "Home shows Continue")
        XCTAssertTrue(continueRow.label.contains("Chapter XI"), "Continue is in chapter XI, not: \(continueRow.label)")
        continueRow.tap()
        XCTAssertTrue(waitFor(app.buttons["player.voice"], "value == 'Avani'"), "her voice is still chosen")
        app.buttons["player.play"].tap()
        XCTAssertTrue(app.litBlocks.firstMatch.waitForExistence(timeout: 30), "Continue plays")
        XCTAssertEqual(litUnit(app.litBlocks.firstMatch), place, "from the sentence it was paused at")
        app.buttons["player.play"].tap()
        keep("5 Continue in her voice")
        app.terminate()

        // Another voice chosen in Settings: Continue plays from the same sentence, by unit.
        relaunch(TestAids.familyAids + ["-selectedTheme", "parchment", "-SVOpen", "voices"] + TestAids.localAudio)
        let saiAnand = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sai Anand Foundation'")).firstMatch
        XCTAssertTrue(saiAnand.waitForExistence(timeout: 20), "the voice list lists the Sai Anand Foundation")
        XCTAssertTrue(app.buttons["Avani"].exists, "and the family voice after the six")
        XCTAssertFalse(app.buttons["voices.addFamily"].exists, "Settings' list has no chapter to add a voice for")
        saiAnand.tap()
        homeButton.tap()
        XCTAssertTrue(continueRow.waitForExistence(timeout: 10))
        continueRow.tap()
        XCTAssertTrue(waitFor(app.buttons["player.voice"], "value == 'Sai Anand Foundation'"))
        app.buttons["player.play"].tap()
        XCTAssertTrue(app.litBlocks.firstMatch.waitForExistence(timeout: 30), "Continue plays in the other voice")
        XCTAssertEqual(litUnit(app.litBlocks.firstMatch), place, "from the same sentence, by unit")
        app.buttons["player.play"].tap()
        keep("6 Continue in another voice")
    }

    /// Remove asks first, and a removed recording stops the player that held it (AmritBani review, finding 4). Mataji's
    /// chapter XI is added and timed at launch ("-SVFamilyAdd") and plays; Settings' Family voices lists it, with Share
    /// and Remove and, in a debug build, no Send to Nikhil (F5). Remove asks with the spec's words; Cancel keeps it.
    /// Remove removes it: the screen goes back to Settings, which has no Family voices row now, and back on chapter XI
    /// nothing plays or is lit, and the voice is the default again.
    func testFamilyVoiceRemoveAsksFirst() throws {
        guard !TestAids.familyAids.isEmpty else { throw XCTSkip("Needs the Simulator and data/raw (TestAids.familyAids).") }
        launch(TestAids.familyVoice + ["-SVOpen", "chapter:11"] + TestAids.localAudio)
        let voice = app.buttons["player.voice"]
        XCTAssertTrue(voice.waitForExistence(timeout: 20))
        XCTAssertTrue(waitFor(voice, "value == 'Mataji'", timeout: 30), "Mataji is added, timed and chosen")
        app.buttons["player.play"].tap()
        XCTAssertTrue(app.litBlocks.firstMatch.waitForExistence(timeout: 30), "her recording plays, lit")
        keep("1 Playing")

        app.navigationBars.buttons["Settings"].tap()
        let row = app.buttons["settings.familyVoices"]
        XCTAssertTrue(scrollTo(row), "Settings has Family voices")
        row.tap()
        let menu = app.buttons["familyVoices.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "her recording is listed")
        XCTAssertEqual(menu.label, "Mataji, Chapter XI")
        XCTAssertTrue(app.staticTexts["Mataji"].exists)
        menu.tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5), "the row offers Share")
        XCTAssertFalse(app.buttons["Send to Nikhil"].exists, "Send to Nikhil is for TestFlight builds only")
        keep("2 The row's actions")
        app.buttons["Remove"].tap()
        let words = "Remove Mataji's recording of Chapter XI? It's deleted from this \(TestAids.device)."
        let question = app.staticTexts[words]
        XCTAssertTrue(question.waitForExistence(timeout: 5), "Remove asks first")
        keep("3 Remove asks")
        // On iOS 27 the question is a popover from the row with no Cancel: a tap outside it is the cancel.
        let cancel = app.buttons["Cancel"]
        if cancel.exists { cancel.tap() } else { app.otherElements["PopoverDismissRegion"].tap() }
        XCTAssertTrue(waitUntilGone(app.staticTexts.matching(NSPredicate(format: "label == %@", words)), timeout: 5), "the question closes")
        XCTAssertTrue(menu.exists, "Cancel keeps it")

        menu.tap()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 5))
        app.buttons["Remove"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        app.sheets.buttons["Remove"].firstMatch.tap()      // the question's, not the menu's
        XCTAssertTrue(waitUntilGone(app.buttons.matching(identifier: "familyVoices.menu"), timeout: 5), "Remove removes it")
        // The last one gone, the screen goes back to Settings by itself (review, nit 6), where the row is gone too.
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "back on Settings")
        XCTAssertFalse(app.buttons["settings.familyVoices"].exists, "no family voice left, so no row")
        keep("4 Removed")
        app.navigationBars.buttons.element(boundBy: 0).tap()        // back to chapter XI
        let play = app.buttons["player.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertNotEqual(play.label, "Pause", "the player stopped")
        XCTAssertEqual(app.litBlocks.count, 0, "nothing is lit")
        XCTAssertEqual(app.buttons["player.voice"].value as? String, "Sai Anand Foundation", "the voice is the default again")
        keep("5 Chapter XI after Remove")
    }

    /// A chapter the family voice hasn't recorded plays in the default voice, by the fallback any voice has (spec 3.3),
    /// and the player says so in the existing words. Mataji has chapter XI only; chapter XII plays in the Sai Anand
    /// Foundation's reading, lit.
    func testFamilyVoiceFallsBackToTheDefault() throws {
        guard !TestAids.familyAids.isEmpty else { throw XCTSkip("Needs the Simulator and data/raw (TestAids.familyAids).") }
        launch(TestAids.familyVoice + ["-SVOpen", "chapter:12"] + TestAids.localAudio)
        let voice = app.buttons["player.voice"]
        XCTAssertTrue(voice.waitForExistence(timeout: 20))
        XCTAssertTrue(waitFor(voice, "value == 'Mataji'", timeout: 30), "Mataji is chosen")
        XCTAssertTrue(app.staticTexts["Chapter XII in the Sai Anand Foundation's reading"].waitForExistence(timeout: 5),
                      "the player says chapter XII plays in the default voice")
        app.buttons["player.play"].tap()
        let lit = app.litBlocks.firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 30), "chapter XII plays, lit")
        XCTAssertTrue(litUnit(lit)?.hasPrefix("12.") == true, "in chapter XII, not \(litUnit(lit) ?? "-")")
        app.buttons["player.play"].tap()
        keep("Chapter XII in the default voice")
    }

    /// The sheet keeps the chapter it opened for while the player moves on underneath (family voices review, B1).
    /// Chapter XI plays from 14 seconds before its end with Follow on; Add a family voice opens over it, and the play
    /// goes on into chapter XII while the sheet waits for a name. The sheet still says Chapter XI, the recording is
    /// timed against chapter XI's text (102 of 102), and Family voices files it under Chapter XI. Before the fix it
    /// said Chapter XII, followed 4 of 120 and was filed under Chapter XII.
    func testFamilyVoiceSheetKeepsItsChapter() throws {
        guard !TestAids.familyAids.isEmpty else { throw XCTSkip("Needs the Simulator and data/raw (TestAids.familyAids).") }
        launch(TestAids.familyAids + ["-SVPlay", "11", "-SVSeek", "818"] + TestAids.localAudio)
        let voice = app.buttons["player.voice"]
        XCTAssertTrue(voice.waitForExistence(timeout: 20))
        XCTAssertTrue(app.litBlocks.firstMatch.waitForExistence(timeout: 30), "chapter XI plays")
        voice.tap()
        let add = app.buttons["voices.addFamily"]
        XCTAssertTrue(app.navigationBars["Voice"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !(add.exists && add.isHittable) { app.collectionViews.firstMatch.swipeUp() }
        add.tap()
        XCTAssertTrue(app.navigationBars["Add a family voice"].waitForExistence(timeout: 10))
        let intro = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Record someone in your family reading'")).firstMatch
        XCTAssertTrue(intro.label.contains("reading Chapter XI,"), "the sheet is for chapter XI, not: \(intro.label)")
        sleep(20)                                   // the play goes on into chapter XII underneath
        XCTAssertTrue(intro.label.contains("reading Chapter XI,"), "still chapter XI after the play moved on, not: \(intro.label)")
        let field = app.textFields["family.name"]
        field.tap()
        field.typeText("Probe")
        app.buttons["family.choose"].tap()
        let result = app.staticTexts["family.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 60))
        XCTAssertEqual(result.label, "Ready. 102 of 102 sentences will be highlighted as Probe reads.", "timed against chapter XI's text")
        keep("Ready, still chapter XI")
        app.buttons["family.done"].tap()
        app.navigationBars.buttons["Settings"].firstMatch.tap()
        let row = app.buttons["settings.familyVoices"]
        XCTAssertTrue(scrollTo(row))
        row.tap()
        let menu = app.buttons["familyVoices.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertEqual(menu.label, "Probe, Chapter XI", "filed under chapter XI")
    }

    /// Replacing asks first (F2): Mataji has chapter XI (added at launch); choosing her name and a recording of XI asks
    /// with the spec's words. Cancel goes back with nothing brought in; Replace brings the new one in, and Family voices
    /// lists one recording of chapter XI for her, not two.
    func testFamilyVoiceReplaceAsksFirst() throws {
        guard !TestAids.familyAids.isEmpty else { throw XCTSkip("Needs the Simulator and data/raw (TestAids.familyAids).") }
        launch(TestAids.familyVoice + ["-SVOpen", "voiceSheet:11"] + TestAids.localAudio)
        XCTAssertTrue(app.navigationBars["Voice"].waitForExistence(timeout: 20))
        let add = app.buttons["voices.addFamily"], mataji = app.buttons["Mataji"]
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline && !(add.exists && add.isHittable && mataji.exists) { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(mataji.exists, "Mataji is in the voice list")
        add.tap()
        let chip = app.buttons["family.chip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "the names already added")
        XCTAssertEqual(chip.label, "Mataji")
        chip.tap()
        XCTAssertTrue(waitFor(chip, "selected == true"), "her name is chosen")
        app.buttons["family.choose"].tap()
        let question = app.staticTexts["Mataji already has a recording of Chapter XI. Replace it?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5), "Replace asks first")
        keep("1 Replace asks")
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.staticTexts["family.result"].waitForExistence(timeout: 3), "Cancel brings nothing in")
        XCTAssertTrue(app.buttons["family.choose"].exists, "back on the first step")
        app.buttons["family.choose"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        app.buttons["Replace"].tap()
        let result = app.staticTexts["family.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 60))
        XCTAssertEqual(result.label, "Ready. 102 of 102 sentences will be highlighted as Mataji reads.")
        app.buttons["family.done"].tap()
        app.navigationBars.buttons["Settings"].firstMatch.tap()
        let row = app.buttons["settings.familyVoices"]
        XCTAssertTrue(scrollTo(row))
        row.tap()
        XCTAssertTrue(app.buttons["familyVoices.menu"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "familyVoices.menu").count, 1, "one recording of chapter XI, not two")
        keep("2 One recording")
    }

    /// A recording is saved before its timing (F3; AmritBani review, finding 2). Closed mid-timing ("-SVFamilySlow"
    /// makes the stand-in transcript take 8 seconds), the sheet goes, the voice isn't chosen and the recording stays.
    /// Opened again, the app times it at launch, and it plays lit.
    func testFamilyVoiceClosedMidTimingIsTimedAtTheNextLaunch() throws {
        guard !TestAids.familyAids.isEmpty else { throw XCTSkip("Needs the Simulator and data/raw (TestAids.familyAids).") }
        launch(TestAids.familyAids + ["-SVFamilySlow", "8", "-SVOpen", "voiceSheet:11"] + TestAids.localAudio)
        XCTAssertTrue(app.navigationBars["Voice"].waitForExistence(timeout: 20))
        let add = app.buttons["voices.addFamily"]
        for _ in 0..<4 where !(add.exists && add.isHittable) { app.collectionViews.firstMatch.swipeUp() }
        add.tap()
        let field = app.textFields["family.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Papaji")
        app.buttons["family.choose"].tap()
        XCTAssertTrue(app.staticTexts["Getting the sentences ready. This can take a minute."].waitForExistence(timeout: 20), "timing")
        keep("1 Timing")
        app.buttons["family.close"].tap()
        XCTAssertTrue(app.navigationBars["Add a family voice"].waitForNonExistence(timeout: 5), "the sheet closes")
        XCTAssertEqual(app.buttons["player.voice"].value as? String, "Sai Anand Foundation", "a voice closed on isn't chosen")
        app.terminate()

        relaunch(TestAids.familyAids + ["-SVOpen", "voiceSheet:11"] + TestAids.localAudio)
        XCTAssertTrue(app.navigationBars["Voice"].waitForExistence(timeout: 20))
        let papaji = app.buttons["Papaji"]
        for _ in 0..<4 where !(papaji.exists && papaji.isHittable) { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(papaji.isHittable, "the recording stayed, as his voice")
        papaji.tap()
        XCTAssertTrue(waitFor(app.buttons["player.voice"], "value == 'Papaji'"))
        app.buttons["player.play"].tap()
        XCTAssertTrue(app.litBlocks.firstMatch.waitForExistence(timeout: 30), "timed at launch, it plays lit")
        app.buttons["player.play"].tap()
        keep("2 Timed at the next launch")
    }

    /// Launches again, keeping what the last launch left (no "-SVFresh"): silent and past onboarding.
    private func relaunch(_ arguments: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-hasSeenOnboarding", "YES", "-SVMute", "YES"] + arguments
        app.launch()
    }

    // MARK: 10. Apple's accessibility audit

    /// Runs Apple's accessibility audit on Home (as used, and on a first launch), a chapter playing, Settings, Voices,
    /// Downloads, About, Help, Favorites, the parayan screen (choosing, and on day 3), search results (with the
    /// keyboard up, and put away), and on the Simulator Add a family voice and Family voices, in each of the four themes, and
    /// lists every issue that isn't expected (AuditRules.expectedReason). It fails when there are any, so the list
    /// shows in the results.
    func testAccessibilityAudit() throws {
        let findings = AuditFindings()
        let names = ["Home", "Home, first launch", "Chapter XI playing", "Settings", "Voices", "Downloads", "About", "Help",
                     "Favorites", "Parayan, choosing", "Parayan, day 3", "Search results", "Search results, keyboard away"]
            // Family voices' two screens (#694), where their aids are (the Simulator with data/raw).
            + (TestAids.familyAids.isEmpty ? [] : ["Add a family voice", "Family voices"])
        for theme in ["sattva", "parchment", "dusk", "lotus"] {
            for name in names {
                // At the default text size, as its flags are filed (test code review nit).
                app = open(TestAids.screen(name), extra: ["-selectedTheme", theme, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
                let label = "\(TestAids.device) \(theme) \(name)"
                keep("Audit \(label)")
                // Contrast in a pass of its own: in one full pass the audit lost the element of contrast flags on
                // Home's rows under the search field (no element, so no rule or measure could apply), while a
                // contrast-only pass names them (#719, Dec 5). Everything else in the second pass.
                try audit(app, label, for: .contrast, findings: findings) { self.app.expectedReason($0, screen: name, size: "default") }
                try audit(app, label, for: XCUIAccessibilityAuditType.all.subtracting(.contrast), findings: findings) {
                    self.app.expectedReason($0, screen: name, size: "default")
                }
                app.terminate()
            }
        }
        findings.report(to: self, title: "Accessibility")
        XCTAssertTrue(findings.issues.isEmpty, "\(findings.issues.count) accessibility issues:\n" + findings.issues.joined(separator: "\n"))
    }
}
