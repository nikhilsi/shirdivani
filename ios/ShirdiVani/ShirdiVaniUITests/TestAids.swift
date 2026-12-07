import XCTest

/// What the UI tests share (#719, docs/testing/test-plan.md): how they launch the app, where the recordings come
/// from, and the screens the audits and sweeps visit. They use the app's debug launch aids (ContentView's
/// "-SVOpen" router and the others named there), so they run against the Debug build.
enum TestAids {
    /// Every launch: past onboarding, from a clean slate (no place, parayan, favorites or settings from an earlier
    /// test), and silent ("-SVMute", so a Simulator test doesn't play out of the Mac's speakers).
    static let base = ["-hasSeenOnboarding", "YES", "-SVFresh", "YES", "-SVMute", "YES"]

    /// On the Simulator, the recordings play from the repo's own copies (data/raw/copies, the same 285 files as
    /// audio.shirdivani.app by size and sha1, checked Dec 5) through "-SVBaseURL", so a slow network can't fail a
    /// test. A device streams as usual, and so does a clone without data/raw (it isn't in git).
    static var localAudio: [String] {
        #if targetEnvironment(simulator)
        let copies = repoRoot.appendingPathComponent("data/raw/copies", isDirectory: true)
        guard FileManager.default.fileExists(atPath: copies.appendingPathComponent("saianand/11.m4a").path) else { return [] }
        return ["-SVBaseURL", copies.absoluteString]
        #else
        return []
        #endif
    }

    /// Family voices (#694): Avani Pandya's chapter XI copy stands in for a family recording ("-SVFamilyFile", for
    /// Choose a recording and "-SVFamilyAdd") and its Mac transcript for the recognizer ("-SVFamilyTranscript", which
    /// also offers family voices), since no Simulator has SpeechTranscriber (FamilyVoiceDebug). Simulator only, from the
    /// repo's data/raw (not in git); empty without it, and on a device, where the Mac's files aren't there.
    static var familyAids: [String] {
        #if targetEnvironment(simulator)
        let file = repoRoot.appendingPathComponent("data/raw/copies/avani/11.m4a")
        let transcript = repoRoot.appendingPathComponent("data/raw/transcripts-copies/avani/11.txt")
        guard FileManager.default.fileExists(atPath: file.path), FileManager.default.fileExists(atPath: transcript.path) else { return [] }
        return ["-SVFamilyFile", file.path, "-SVFamilyTranscript", transcript.path]
        #else
        return []
        #endif
    }

    /// A family voice, Mataji, with her recording of chapter XI saved and timed at launch, and chosen.
    static var familyVoice: [String] { familyAids.isEmpty ? [] : familyAids + ["-SVFamilyAdd", "Mataji:11"] }

    /// The repo's root, from this file's place in it (ios/ShirdiVani/ShirdiVaniUITests).
    static var repoRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// "iPhone" or "iPad", for the names of what a test keeps.
    static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    /// A screen to visit: its name, its launch arguments, the element that shows it has arrived and is ready (the
    /// lit sentence for a playing chapter), and a step to take once it's open, which says whether it worked. A
    /// screen that doesn't arrive fails the test (test code review S5: open() only slept, so a screen that never
    /// came was audited as whatever was there).
    struct Screen {
        let name: String
        let arguments: [String]
        let ready: (XCUIApplication) -> XCUIElement
        var plays = false
        var then: ((XCUIApplication) -> Bool)? = nil
        /// Whether the screen can scroll (a list or a scroll view; all but the share card), so testSweep takes a second
        /// look at AX-XL after a swipe up. One that fits on the screen gets the same look twice.
        var scrolls = true
    }

    /// A running parayan on day 3 with its date fixed, so the screens show today, a day done and Mark unread.
    static let parayanDay3 = ["-SVParayan", "saptah:2026-12-03:2", "-SVToday", "2026-12-05"]

    /// Every screen and sheet in the app (spec 3), for the sweeps. The audit walk-through uses some of them. With the
    /// environment variable SV_SCREENS (xcodebuild's TEST_RUNNER_SV_SCREENS), only the screens it names, split by "|":
    /// for a run of a few screens on another device.
    static var screens: [Screen] {
        let only = ProcessInfo.processInfo.environment["SV_SCREENS"].map { Set($0.split(separator: "|").map(String.init)) }
        return allScreens.filter { only?.contains($0.name) ?? true }
    }

    private static var allScreens: [Screen] {
        func bar(_ title: String) -> (XCUIApplication) -> XCUIElement { { $0.navigationBars[title] } }
        func button(_ id: String) -> (XCUIApplication) -> XCUIElement { { $0.buttons[id] } }
        // An onboarding page's title, in the page's own scroll view, since Home stays in the tree under the cover.
        func pageTitle(_ label: String) -> (XCUIApplication) -> XCUIElement { { $0.scrollViews.staticTexts[label] } }
        return [
            Screen(name: "Home", arguments: ["-SVPlace", "11.20"] + parayanDay3, ready: button("home.continue")),
            // With no place and no parayan the chapter rows start higher, in the clear above the search field.
            Screen(name: "Home, first launch", arguments: [], ready: button("home.parayan")),
            Screen(name: "Chapter XI", arguments: ["-SVPlace", "11.20", "-SVOpen", "chapter:11"], ready: bar("Chapter XI")),
            Screen(name: "Chapters XLIII & XLIV", arguments: ["-SVOpen", "chapter:43-44"], ready: bar("Chapters XLIII & XLIV")),
            // Opened at a search result or a favorite: the sentence marked, with its tint (phone test T20).
            Screen(name: "Chapter XXIII, marked", arguments: ["-SVOpen", "favorite:23.32"],
                   ready: { $0.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'reader.block' AND value == 'marked 23.32'")).firstMatch }),
            Screen(name: "Chapter XI playing", arguments: ["-SVPlay", "11", "-SVSeek", "60"] + localAudio,
                   ready: { $0.litBlocks.firstMatch }, plays: true),
            Screen(name: "Voice sheet", arguments: ["-SVOpen", "voiceSheet:11"], ready: bar("Voice")),
            Screen(name: "Settings", arguments: ["-SVOpen", "settings"], ready: bar("Settings")),
            Screen(name: "Voices", arguments: ["-SVOpen", "voices"], ready: bar("Voice")),
            Screen(name: "Downloads", arguments: ["-SVOpen", "downloads"], ready: bar("Downloads")),
            Screen(name: "About", arguments: ["-SVOpen", "about"], ready: bar("About")),
            // With family voices offered (on the Simulator through familyAids), so Help shows their entry (#694).
            Screen(name: "Help", arguments: familyAids + ["-SVOpen", "help"], ready: bar("Help")),
            Screen(name: "Favorites", arguments: ["-SVFavorites", "11.42,23.32", "-SVOpen", "favorites"], ready: button("favorites.row")),
            // Markers near the top: a List builds only the rows on screen, and at the larger sizes Start and Mark read
            // are below it (first sweep, Dec 6).
            Screen(name: "Parayan, choosing", arguments: ["-SVToday", "2026-12-05", "-SVOpen", "parayan"],
                   ready: button("parayan.schedule.saptah")),
            Screen(name: "Parayan, day 3", arguments: parayanDay3 + ["-SVOpen", "parayan"],
                   ready: { $0.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Day 3 of 7'")).firstMatch }),
            Screen(name: "Onboarding", arguments: ["-SVOpen", "onboarding"], ready: button("Skip")),
            // Pages 2 and 3 (O2 and O3) through OnboardingView's own aid, "-SVOnboardingPage", which counts from 0.
            // Each is ready on its title, and its step checks the title is on the screen, so a page kept beside the one
            // showing can't stand in for it (on Dec 6, on the iPhone, only the page showing had its title in the tree).
            Screen(name: "Onboarding, page 2", arguments: ["-SVOnboardingPage", "1", "-SVOpen", "onboarding"],
                   ready: pageTitle("Parayan"), then: { pageTitle("Parayan")($0).isHittable }),
            Screen(name: "Onboarding, page 3", arguments: ["-SVOnboardingPage", "2", "-SVOpen", "onboarding"],
                   ready: pageTitle("Settings"), then: { pageTitle("Settings")($0).isHittable }),
            Screen(name: "Search results", arguments: ["-SVOpen", "search:Shama snake"], ready: button("search.result.23.32"),
                   then: { app in app.keyboards.firstMatch.waitForExistence(timeout: 5) }),
            // Apple's audit flagged nothing in the results' rows with the keyboard up (first run, Dec 5), so they're
            // looked at with it put away too: the keyboard's Search key, as a person would.
            Screen(name: "Search results, keyboard away", arguments: ["-SVOpen", "search:Shama snake"], ready: button("search.result.23.32"),
                   then: { app in
                       let key = app.keyboards.buttons.matching(NSPredicate(format: "label ==[c] 'search'")).firstMatch
                       guard key.waitForExistence(timeout: 5) else { return false }
                       key.tap()
                       return app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
                   }),
            // A picture fitted to its sheet, which doesn't scroll.
            Screen(name: "Share card", arguments: ["-SVOpen", "card:11.42"], ready: { $0.images["Share card for 11.42"] }, scrolls: false),
        ] + (familyAids.isEmpty ? [] : familyScreens)
    }

    /// Family voices' screens (#694), on the Simulator through familyAids; left out where those aren't (a device, or a
    /// clone without data/raw).
    private static var familyScreens: [Screen] {
        func bar(_ title: String) -> (XCUIApplication) -> XCUIElement { { $0.navigationBars[title] } }
        func button(_ id: String) -> (XCUIApplication) -> XCUIElement { { $0.buttons[id] } }
        return [
            // The voice list ends with the family voice and Add a
            // family voice, below the sheet's first height: the step raises it and waits for both (Mataji is timed at launch).
            Screen(name: "Voice sheet, family voice", arguments: familyVoice + ["-SVOpen", "voiceSheet:11"], ready: bar("Voice"),
                   then: { app in
                       // Swipes on the sheet's list, not the chapter behind it, until its end shows: a few at the larger
                       // sizes. Mataji's row comes once she's timed, a few seconds after launch.
                       let add = app.buttons["voices.addFamily"], mataji = app.buttons["Mataji"]
                       let deadline = Date().addingTimeInterval(20)
                       while Date() < deadline && !(add.exists && add.isHittable && mataji.exists) {
                           app.collectionViews.firstMatch.swipeUp()
                       }
                       return add.isHittable && mataji.exists
                   }),
            Screen(name: "Add a family voice", arguments: familyVoice + ["-SVOpen", "addFamilyVoice:11"], ready: bar("Add a family voice"),
                   then: { app in app.buttons["family.chip"].waitForExistence(timeout: 20) }),
            Screen(name: "Add a family voice, recording", arguments: familyAids + ["-SVOpen", "familyRecord:11"], ready: button("family.start")),
            // While recording and paused, 12:34 in ("-SVFamilyRecorder"; no Simulator test can use the microphone).
            Screen(name: "Add a family voice, recording on", arguments: familyAids + ["-SVOpen", "familyRecord:11", "-SVFamilyRecorder", "recording"],
                   ready: button("family.pause")),
            Screen(name: "Add a family voice, paused", arguments: familyAids + ["-SVOpen", "familyRecord:11", "-SVFamilyRecorder", "paused"],
                   ready: button("family.resume")),
            // The whole path after the recognizer: a name, Choose a recording (the aid's file), then Ready.
            Screen(name: "Add a family voice, ready", arguments: familyAids + ["-SVOpen", "addFamilyVoice:11"], ready: bar("Add a family voice"),
                   then: { app in
                       let field = app.textFields["family.name"]
                       guard field.waitForExistence(timeout: 10) else { return false }
                       field.tap()
                       field.typeText("Avani")
                       app.buttons["family.choose"].tap()
                       return app.staticTexts["family.result"].waitForExistence(timeout: 60)
                   }),
            Screen(name: "Settings, family voice", arguments: familyVoice + ["-SVOpen", "settings"], ready: button("settings.familyVoices")),
            // Send to Nikhil shows in TestFlight builds only; "-SVTestFlight" shows it here.
            Screen(name: "Family voices", arguments: familyVoice + ["-SVTestFlight", "YES", "-SVOpen", "familyVoices"],
                   ready: button("familyVoices.menu")),
            Screen(name: "Family voices, removing", arguments: familyVoice + ["-SVOpen", "familyVoices"], ready: button("familyVoices.menu"),
                   then: { app in
                       app.buttons["familyVoices.menu"].tap()
                       let remove = app.buttons["Remove"]
                       guard remove.waitForExistence(timeout: 5) else { return false }
                       remove.tap()
                       return app.staticTexts["Remove Mataji's recording of Chapter XI? It's deleted from this \(device)."].waitForExistence(timeout: 5)
                   }),
        ]
    }

    /// A screen by name, whatever SV_SCREENS says.
    static func screen(_ name: String) -> Screen {
        allScreens.first { $0.name == name }!
    }
}

extension XCTestCase {
    /// Keeps a screenshot in the result bundle under this name.
    func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Keeps a list in the result bundle under this name.
    func keepList(_ lines: [String], _ name: String, empty: String = "None.") {
        let list = XCTAttachment(string: lines.isEmpty ? empty : lines.joined(separator: "\n"))
        list.name = name
        list.lifetime = .keepAlways
        add(list)
    }

    /// Opens a screen and waits until it's ready to look at: its marker element is there (a playing chapter's lit
    /// sentence, within 30 seconds), then its step has worked. Either missing fails the test.
    func open(_ screen: TestAids.Screen, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = TestAids.base + extra + screen.arguments
        app.launch()
        let arrived = screen.ready(app).waitForExistence(timeout: screen.plays ? 30 : 20)
        XCTAssertTrue(arrived, "\(screen.name) arrived (its marker is there)")
        sleep(2)                                    // the screen settles: sheets and lists finish moving
        if let then = screen.then {
            XCTAssertTrue(then(app), "\(screen.name): its step worked")
            sleep(2)
        }
        return app
    }
}

extension XCUIApplication {
    /// Blocks drawn as being read: each block of the reader has the test name "reader.block", and the lit one
    /// carries the selected trait (and, in debug builds, the value "lit <unit>").
    var litBlocks: XCUIElementQuery {
        descendants(matching: .any).matching(NSPredicate(format: "identifier == 'reader.block' AND selected == true"))
    }

    /// One line about an element for a report: its type, label, test name and frame (its size is the tap area).
    func describe(_ element: XCUIElement?) -> String {
        guard let element else { return "no element" }
        return "\(element.elementType) \"\(element.label)\" [\(element.identifier)] at \(element.frame.integral)"
    }
}
