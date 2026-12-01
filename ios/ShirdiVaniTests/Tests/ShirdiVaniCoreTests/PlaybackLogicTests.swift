import XCTest
@testable import ShirdiVaniCore

/// Spec 7, step 5: the player's rules that can go wrong quietly. The unit lit at a time (with dark units), where
/// a tap starts, Previous and Next, the next-chapter queue, the saved place with its seconds, and the speed.
final class PlaybackLogicTests: XCTestCase {

    /// Five units back to back; 11.3 failed its timing check.
    private let entries: [TimingEntry] = [
        TimingEntry(id: "11.1", start: 1.0, end: 2.0, passed: true),
        TimingEntry(id: "11.2", start: 2.0, end: 10.0, passed: true),
        TimingEntry(id: "11.3", start: 10.0, end: 14.0, passed: false),
        TimingEntry(id: "11.4", start: 14.0, end: 20.0, passed: true),
        TimingEntry(id: "11.5", start: 20.0, end: 25.0, passed: true),
    ]

    // MARK: The unit lit

    func testNothingIsLitBeforeTheFirstUnit() {
        XCTAssertNil(PlaybackLogic.entryIndex(at: 0.5, in: entries))
        XCTAssertNil(PlaybackLogic.litUnit(at: 0.5, in: entries))
    }

    func testTheUnitStartingAtOrBeforeTheTimeIsLit() {
        XCTAssertEqual(PlaybackLogic.litUnit(at: 1.0, in: entries), "11.1")
        XCTAssertEqual(PlaybackLogic.litUnit(at: 9.99, in: entries), "11.2")
        XCTAssertEqual(PlaybackLogic.litUnit(at: 14.0, in: entries), "11.4")
        XCTAssertNil(PlaybackLogic.litUnit(at: 100, in: entries))                // past the last unit's end
    }

    /// A reader's own passage between two units (Avani's aarti before the Epilogue's closing line): the unit
    /// before it ends at its last word, and nothing is lit until the next unit starts.
    func testNothingIsLitInAGapAfterAUnitsEnd() {
        let gap = [
            TimingEntry(id: "E.49", start: 459.06, end: 467.76, passed: true),
            TimingEntry(id: "E.50", start: 549.3, end: 552.18, passed: true),
        ]
        XCTAssertEqual(PlaybackLogic.litUnit(at: 467.0, in: gap), "E.49")
        XCTAssertNil(PlaybackLogic.litUnit(at: 500.0, in: gap))
        XCTAssertEqual(PlaybackLogic.litUnit(at: 549.3, in: gap), "E.50")
        XCTAssertEqual(PlaybackLogic.playingUnit(at: 500.0, in: gap), "E.49")   // the place still records E.49
    }

    func testADarkUnitLightsNothingButStillCountsAsPlaying() {
        XCTAssertNil(PlaybackLogic.litUnit(at: 12, in: entries))
        XCTAssertEqual(PlaybackLogic.playingUnit(at: 12, in: entries), "11.3")
    }

    func testNoEntriesLightNothing() {
        XCTAssertNil(PlaybackLogic.litUnit(at: 5, in: []))
        XCTAssertNil(PlaybackLogic.startTime(fromUnit: "11.1", in: []))
    }

    // MARK: Tap to play

    func testATapOnALitUnitStartsAtItsStart() {
        XCTAssertEqual(PlaybackLogic.startTime(fromUnit: "11.4", in: entries), 14.0)
    }

    func testATapOnADarkUnitStartsAtTheNextLitOne() {
        XCTAssertEqual(PlaybackLogic.startTime(fromUnit: "11.3", in: entries), 14.0)
    }

    func testADarkLastUnitStartsAtItsOwnEstimate() {
        let tail = [TimingEntry(id: "E.1", start: 0, end: 5, passed: true), TimingEntry(id: "E.2", start: 5, end: 9, passed: false)]
        XCTAssertEqual(PlaybackLogic.startTime(fromUnit: "E.2", in: tail), 5)
    }

    func testAUnitNotInTheChapterHasNoStart() {
        XCTAssertNil(PlaybackLogic.startTime(fromUnit: "12.1", in: entries))
    }

    // MARK: Previous and Next

    func testNextSkipsADarkUnit() {
        XCTAssertEqual(PlaybackLogic.nextStart(after: 3, in: entries), 14.0)
    }

    func testNextAtTheLastUnitIsNil() {
        XCTAssertNil(PlaybackLogic.nextStart(after: 21, in: entries))
    }

    func testPreviousRestartsTheUnitAfterTwoSeconds() {
        XCTAssertEqual(PlaybackLogic.previousStart(before: 17, in: entries), 14.0)
    }

    func testPreviousGoesBackPastADarkUnitEarlyInAUnit() {
        XCTAssertEqual(PlaybackLogic.previousStart(before: 14.5, in: entries), 2.0)
    }

    func testPreviousBeforeTheFirstUnitIsNil() {
        XCTAssertNil(PlaybackLogic.previousStart(before: 0.2, in: entries))
    }

    // MARK: The next-chapter queue

    private let order = ["1", "2", "16-17", "18-19", "E"]

    private func voice(_ keys: [String]) -> Voice {
        Voice(id: "avani", name: "Avani Pandya",
              readings: Dictionary(uniqueKeysWithValues: keys.map { ($0, AudioFile(file: "avani/\($0).m4a", seconds: 600, bytes: 1)) }))
    }

    func testThePlaylistRunsFromTheChapterToTheEndOfTheBook() {
        XCTAssertEqual(PlaybackLogic.playlist(from: "16-17", order: order, voice: voice(order)), ["16-17", "18-19", "E"])
    }

    func testThePlaylistSkipsChaptersTheVoiceDoesntRead() {
        XCTAssertEqual(PlaybackLogic.playlist(from: "1", order: order, voice: voice(["1", "18-19", "E"])), ["1", "18-19", "E"])
    }

    func testAChapterNotInTheBookGivesNoPlaylist() {
        XCTAssertEqual(PlaybackLogic.playlist(from: "99", order: order, voice: voice(order)), [])
    }

    // MARK: The place

    func testAPlaceFromThePlayerResumesAtItsSeconds() {
        let place = ContinuePlace(chapter: "11", unit: "11.2", seconds: 6.5)
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries), 6.5)
    }

    func testAPlaceFromReadingResumesAtItsUnit() {
        let place = ContinuePlace(chapter: "11", unit: "11.3")
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries), 14.0)      // dark: the next lit unit
    }

    func testThePlaceSavedWhilePlayingIsTheUnitPlayingWithItsSeconds() {
        let place = PlaybackLogic.place(chapter: "11", time: 12, entries: entries, firstUnit: "11.1")
        XCTAssertEqual(place, ContinuePlace(chapter: "11", unit: "11.3", seconds: 12))
    }

    func testThePlaceBeforeTheFirstUnitIsTheFirstUnit() {
        let place = PlaybackLogic.place(chapter: "11", time: 0.3, entries: entries, firstUnit: "11.1")
        XCTAssertEqual(place, ContinuePlace(chapter: "11", unit: "11.1", seconds: 0.3))
    }

    func testAPlaceWithSecondsSurvivesSavingAndLoading() throws {
        let place = ContinuePlace(chapter: "16-17", unit: "16-17.40", seconds: 312.25)
        let back = try JSONDecoder().decode(ContinuePlace.self, from: JSONEncoder().encode(place))
        XCTAssertEqual(back, place)
    }

    func testAnOldPlaceWithoutSecondsStillLoads() throws {
        let back = try JSONDecoder().decode(ContinuePlace.self, from: Data(#"{"chapter":"11","unit":"11.4"}"#.utf8))
        XCTAssertEqual(back, ContinuePlace(chapter: "11", unit: "11.4"))
        XCTAssertEqual(PlaybackLogic.resumeTime(place: back, entries: entries), 14.0)
    }

    // MARK: Speed

    func testTheSevenSpeeds() {
        XCTAssertEqual(PlaybackLogic.speeds, [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2])
    }

    func testASavedSpeedIsKeptAndAnUnknownOneFallsBackToOne() {
        XCTAssertEqual(PlaybackLogic.speed(saved: 0.75), 0.75)
        XCTAssertEqual(PlaybackLogic.speed(saved: 0), 1)          // nothing saved yet
        XCTAssertEqual(PlaybackLogic.speed(saved: 3), 1)
    }
}
