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

    /// The repo's root, from this file's place in it (ios/ShirdiVani/ShirdiVaniUITests).
    static var repoRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// "iPhone" or "iPad", for the names of what a test keeps.
    static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    /// A screen to visit: its name, its launch arguments, whether it plays (then the test waits for the lit
    /// sentence before looking), and a step to take once it's open.
    struct Screen {
        let name: String
        let arguments: [String]
        var plays = false
        var then: ((XCUIApplication) -> Void)? = nil
    }

    /// A running parayan on day 3 with its date fixed, so the screens show today, a day done and Mark unread.
    static let parayanDay3 = ["-SVParayan", "saptah:2026-12-03:2", "-SVToday", "2026-12-05"]

    /// Every screen and sheet in the app (spec 3), for the sweeps. The audit walk-through uses some of them.
    static var screens: [Screen] {
        [
            Screen(name: "Home", arguments: ["-SVPlace", "11.20"] + parayanDay3),
            // With no place and no parayan the chapter rows start higher, in the clear above the search field.
            Screen(name: "Home, first launch", arguments: []),
            Screen(name: "Chapter XI", arguments: ["-SVPlace", "11.20", "-SVOpen", "chapter:11"]),
            Screen(name: "Chapters XLIII & XLIV", arguments: ["-SVOpen", "chapter:43-44"]),
            Screen(name: "Chapter XI playing", arguments: ["-SVPlay", "11", "-SVSeek", "60"] + localAudio, plays: true),
            Screen(name: "Voice sheet", arguments: ["-SVOpen", "voiceSheet:11"]),
            Screen(name: "Settings", arguments: ["-SVOpen", "settings"]),
            Screen(name: "Voices", arguments: ["-SVOpen", "voices"]),
            Screen(name: "Downloads", arguments: ["-SVOpen", "downloads"]),
            Screen(name: "About", arguments: ["-SVOpen", "about"]),
            Screen(name: "Help", arguments: ["-SVOpen", "help"]),
            Screen(name: "Favorites", arguments: ["-SVFavorites", "11.42,23.32", "-SVOpen", "favorites"]),
            Screen(name: "Parayan, choosing", arguments: ["-SVToday", "2026-12-05", "-SVOpen", "parayan"]),
            Screen(name: "Parayan, day 3", arguments: parayanDay3 + ["-SVOpen", "parayan"]),
            Screen(name: "Onboarding", arguments: ["-SVOpen", "onboarding"]),
            Screen(name: "Search results", arguments: ["-SVOpen", "search:Shama snake"]),
            // Apple's audit flagged nothing in the results' rows with the keyboard up (first run, Dec 5), so they're
            // looked at with it put away too: the keyboard's Search key, as a person would.
            Screen(name: "Search results, keyboard away", arguments: ["-SVOpen", "search:Shama snake"], then: { app in
                let key = app.keyboards.buttons.matching(NSPredicate(format: "label ==[c] 'search'")).firstMatch
                if key.waitForExistence(timeout: 5) { key.tap() }
            }),
            Screen(name: "Share card", arguments: ["-SVOpen", "card:11.42"]),
        ]
    }

    static func screen(_ name: String) -> Screen {
        screens.first { $0.name == name }!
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

    /// Opens a screen and waits until it's ready to look at: a playing chapter until a sentence is lit.
    func open(_ screen: TestAids.Screen, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = TestAids.base + extra + screen.arguments
        app.launch()
        if screen.plays {
            _ = app.litBlocks.firstMatch.waitForExistence(timeout: 30)
        } else {
            sleep(4)
        }
        if let then = screen.then {
            then(app)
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
