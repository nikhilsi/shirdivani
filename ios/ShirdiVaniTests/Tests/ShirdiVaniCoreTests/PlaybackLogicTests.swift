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

    // MARK: The word lit (#716)

    /// 11.2 has word times: four words starting at 2, 3, 5 and 8; 11.4 lights whole.
    private let wordEntries: [TimingEntry] = [
        TimingEntry(id: "11.1", start: 1.0, end: 2.0, passed: true),
        TimingEntry(id: "11.2", start: 2.0, end: 10.0, passed: true, words: [3.0, 5.0, 8.0]),
        TimingEntry(id: "11.3", start: 10.0, end: 14.0, passed: false, words: [11.0]),
        TimingEntry(id: "11.4", start: 14.0, end: 20.0, passed: true),
    ]

    func testTheWordStartingAtOrBeforeTheTimeIsLit() {
        XCTAssertEqual(PlaybackLogic.litWord(at: 2.0, in: wordEntries), .init(unit: "11.2", index: 0, count: 4))
        XCTAssertEqual(PlaybackLogic.litWord(at: 2.99, in: wordEntries)?.index, 0)
        XCTAssertEqual(PlaybackLogic.litWord(at: 3.0, in: wordEntries)?.index, 1)
        XCTAssertEqual(PlaybackLogic.litWord(at: 7.9, in: wordEntries)?.index, 2)
        XCTAssertEqual(PlaybackLogic.litWord(at: 9.9, in: wordEntries)?.index, 3)
    }

    func testNoWordIsLitWithoutWordTimesOrOutsideALitUnit() {
        XCTAssertNil(PlaybackLogic.litWord(at: 0.5, in: wordEntries), "before the first unit")
        XCTAssertNil(PlaybackLogic.litWord(at: 1.5, in: wordEntries), "a unit without word times lights whole")
        XCTAssertNil(PlaybackLogic.litWord(at: 11.5, in: wordEntries), "a dark unit lights nothing")
        XCTAssertNil(PlaybackLogic.litWord(at: 15.0, in: wordEntries))
        XCTAssertNil(PlaybackLogic.litWord(at: 1.0, in: []))
    }

    func testNoWordIsLitInAGapAfterAUnitsEnd() {
        let gap = [TimingEntry(id: "11.2", start: 2.0, end: 4.0, passed: true, words: [3.0]),
                   TimingEntry(id: "11.3", start: 6.0, end: 8.0, passed: true)]
        XCTAssertEqual(PlaybackLogic.litWord(at: 3.5, in: gap)?.index, 1)
        XCTAssertNil(PlaybackLogic.litWord(at: 4.5, in: gap))
    }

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

    /// Nergish's chapter 15 starts its title at 0.0. The end of a play puts the clock back to 0: nothing is lit or
    /// playing there until it plays again (#716 and #717 review, aside). Playing, 0 lights the title as before.
    func testNothingIsLitAfterAPlayEndsEvenWhenTheFirstUnitStartsAtZero() {
        let fromZero = [
            TimingEntry(id: "15.1", start: 0.0, end: 2.22, passed: true),
            TimingEntry(id: "15.2", start: 2.22, end: 9.0, passed: true, words: [3.0, 5.0]),
        ]
        XCTAssertEqual(PlaybackLogic.readingNow(at: 0, in: fromZero, finished: true), .init())
        XCTAssertEqual(PlaybackLogic.readingNow(at: 4, in: fromZero, finished: true), .init())
        XCTAssertEqual(PlaybackLogic.readingNow(at: 0, in: fromZero, finished: false), .init(unit: "15.1", playing: "15.1"))
        XCTAssertEqual(PlaybackLogic.readingNow(at: 4, in: fromZero, finished: false),
                       .init(unit: "15.2", playing: "15.2", word: .init(unit: "15.2", index: 1, count: 3)))
        // A dark unit still plays, unlit, as litUnit and playingUnit say.
        XCTAssertEqual(PlaybackLogic.readingNow(at: 12, in: entries, finished: false), .init(unit: nil, playing: "11.3"))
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

    // MARK: The next-chapter queue, and the fallback through the default and backup voices (spec 3.3)

    private let order = ["1", "2", "6", "8", "16-17", "18-19", "20", "E"]

    private func voice(_ keys: [String], id: String = "avani", leftOut: [String: String]? = nil) -> Voice {
        Voice(id: id, name: id.capitalized,
              readings: Dictionary(uniqueKeysWithValues: keys.map { ($0, AudioFile(file: "\(id)/\($0).m4a", seconds: 600, bytes: 1)) }),
              leftOut: leftOut)
    }

    private func keysAndVoices(_ list: [PlaybackLogic.PlaylistEntry]) -> [String] {
        list.map { "\($0.key):\($0.voice.id)" }
    }

    /// The real catalog's shape (Dec 1): Sai Anand is the default and lacks chapters 6, 8 and 20 (incomplete,
    /// so left out of its readings); Avani is the backup and reads them all; a third voice lacks chapter 2.
    private var saianand: Voice { voice(order.filter { !["6", "8", "20"].contains($0) }, id: "saianand",
                                        leftOut: ["6": "cut short", "8": "cut short", "20": "stops before the closing extract"]) }
    private var avani: Voice { voice(order, id: "avani") }
    private var catalog: VoiceCatalog {
        VoiceCatalog(baseUrl: "https://audio.shirdivani.app/", defaultVoice: "saianand", backupVoice: "avani",
                     voices: [saianand, avani, voice(order.filter { $0 != "2" }, id: "nergish")])
    }

    func testThePlaylistRunsFromTheChapterToTheEndOfTheBook() {
        XCTAssertEqual(keysAndVoices(PlaybackLogic.playlist(from: "16-17", order: order, voices: [avani])),
                       ["16-17:avani", "18-19:avani", "20:avani", "E:avani"])
    }

    func testTheFallbackOrderIsChosenThenDefaultThenBackup() {
        let nergish = catalog.voice("nergish")
        XCTAssertEqual(catalog.fallbackOrder(chosen: nergish).map(\.id), ["nergish", "saianand", "avani"])
        XCTAssertEqual(catalog.fallbackOrder(chosen: catalog.defaultVoiceEntry).map(\.id), ["saianand", "avani"])
        XCTAssertEqual(catalog.fallbackOrder(chosen: nil).map(\.id), ["saianand", "avani"])
    }

    func testTheDefaultVoicesIncompleteChaptersPlayInTheBackupVoice() {
        let voices = catalog.fallbackOrder(chosen: catalog.defaultVoiceEntry)
        XCTAssertEqual(keysAndVoices(PlaybackLogic.playlist(from: "1", order: order, voices: voices)),
                       ["1:saianand", "2:saianand", "6:avani", "8:avani", "16-17:saianand", "18-19:saianand", "20:avani", "E:saianand"])
    }

    func testAChosenVoicesMissingChapterPlaysInTheDefaultBeforeTheBackup() {
        let voices = catalog.fallbackOrder(chosen: catalog.voice("nergish"))
        XCTAssertEqual(PlaybackLogic.voice(for: "2", in: voices)?.id, "saianand")
        XCTAssertEqual(PlaybackLogic.voice(for: "6", in: voices)?.id, "nergish")
    }

    func testAChapterNoVoiceReadsIsSkipped() {
        let a = voice(["1", "E"], id: "avani")
        let other = voice(["1"], id: "other")
        XCTAssertEqual(keysAndVoices(PlaybackLogic.playlist(from: "1", order: order, voices: [other, a])),
                       ["1:other", "E:avani"])
    }

    func testAChapterNotInTheBookGivesNoPlaylist() {
        XCTAssertEqual(PlaybackLogic.playlist(from: "99", order: order, voices: [avani]), [])
    }

    func testAChapterCanPlayWhenAnyVoiceInTheOrderReadsIt() {
        let voices = catalog.fallbackOrder(chosen: catalog.defaultVoiceEntry)
        XCTAssertTrue(PlaybackLogic.canPlay("6", voices: voices))
        XCTAssertFalse(PlaybackLogic.canPlay("99", voices: voices))
        XCTAssertFalse(PlaybackLogic.canPlay("6", voices: [saianand]))
    }

    func testTheCatalogDecodesWithAndWithoutABackupVoice() throws {
        let dec = JSONDecoder(); dec.keyDecodingStrategy = .convertFromSnakeCase
        let withBackup = try dec.decode(VoiceCatalog.self, from: Data(#"{"base_url":"b","default_voice":"saianand","backup_voice":"avani","voices":[{"id":"saianand","name":"S","readings":{},"left_out":{"6":"cut short"}},{"id":"avani","name":"A","readings":{}}]}"#.utf8))
        XCTAssertEqual(withBackup.backupVoiceEntry?.id, "avani")
        XCTAssertEqual(withBackup.voice("saianand")?.leftOut?["6"], "cut short")
        let older = try dec.decode(VoiceCatalog.self, from: Data(#"{"base_url":"b","default_voice":"avani","voices":[{"id":"avani","name":"A","readings":{}}]}"#.utf8))
        XCTAssertNil(older.backupVoiceEntry)
        XCTAssertEqual(older.fallbackOrder(chosen: nil).map(\.id), ["avani"])
    }

    // MARK: The place (spec 3.4)

    func testAPlaceFromThePlayerResumesAtItsSecondsInTheSameVoice() {
        let place = ContinuePlace(chapter: "11", unit: "11.2", seconds: 6.5, voice: "avani")
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "avani"), 6.5)
    }

    func testAPlaceFromAnotherVoiceResumesAtItsUnitNotItsSeconds() {
        // 6.5 s into one voice's recording is somewhere else in another's: the unit decides (finding 4).
        let place = ContinuePlace(chapter: "11", unit: "11.4", seconds: 6.5, voice: "avani")
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "saianand"), 14.0)
    }

    /// A place saved before places carried a voice could be in Avani's voice (the first default) or another, so
    /// the unit decides in every voice: the default changed to Sai Anand on Dec 1.
    func testAPlaceSavedBeforePlacesHadAVoiceResumesAtItsUnit() {
        let place = ContinuePlace(chapter: "11", unit: "11.4", seconds: 6.5)
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "avani"), 14.0)
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "saianand"), 14.0)
    }

    /// A place Avani's voice saved (the default before Dec 1) resumes by its unit in Sai Anand's, the new default.
    func testAnAvaniPlaceResumesByUnitInSaiAnandsVoice() {
        let place = ContinuePlace(chapter: "11", unit: "11.2", seconds: 6.5, voice: "avani")
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "saianand"), 2.0)
    }

    func testAPlaceFromReadingResumesAtItsUnit() {
        let place = ContinuePlace(chapter: "11", unit: "11.3")
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "avani"), 14.0)   // dark: the next lit unit
    }

    func testThePlaceSavedWhilePlayingIsTheUnitPlayingWithItsSecondsAndVoice() {
        let place = PlaybackLogic.place(chapter: "11", time: 12, entries: entries, firstUnit: "11.1", voice: "avani")
        XCTAssertEqual(place, ContinuePlace(chapter: "11", unit: "11.3", seconds: 12, voice: "avani"))
    }

    func testThePlaceBeforeTheFirstUnitIsTheFirstUnit() {
        let place = PlaybackLogic.place(chapter: "11", time: 0.3, entries: entries, firstUnit: "11.1", voice: "avani")
        XCTAssertEqual(place, ContinuePlace(chapter: "11", unit: "11.1", seconds: 0.3, voice: "avani"))
    }

    func testAPlaceWithSecondsAndVoiceSurvivesSavingAndLoading() throws {
        let place = ContinuePlace(chapter: "16-17", unit: "16-17.40", seconds: 312.25, voice: "avani")
        let back = try JSONDecoder().decode(ContinuePlace.self, from: JSONEncoder().encode(place))
        XCTAssertEqual(back, place)
    }

    func testAnOldPlaceWithoutSecondsOrVoiceStillLoads() throws {
        let back = try JSONDecoder().decode(ContinuePlace.self, from: Data(#"{"chapter":"11","unit":"11.4"}"#.utf8))
        XCTAssertEqual(back, ContinuePlace(chapter: "11", unit: "11.4"))
        XCTAssertEqual(PlaybackLogic.resumeTime(place: back, entries: entries, voice: "avani"), 14.0)
    }

    /// Player review finding 1. Play chapter 11 and pause; read chapter 30 without audio, which moves Continue;
    /// then the phone locks, a call comes in and the headphones come out. Continue stays at chapter 30.
    func testAPausedPlayerDoesNotPutItsPlaceBackOverTheReaders() {
        var continuePlace: ContinuePlace?
        var isPlaying = true
        let playerPlace = ContinuePlace(chapter: "11", unit: "11.16", seconds: 124.2, voice: "avani")
        func player(_ event: PlaybackLogic.PlaceEvent) {
            if PlaybackLogic.writesPlace(on: event, isPlaying: isPlaying) { continuePlace = playerPlace }
        }
        player(.tick)                       // playing chapter 11
        player(.pause)                      // the moment playing stops: written
        isPlaying = false
        XCTAssertEqual(continuePlace, playerPlace)
        continuePlace = ContinuePlace(chapter: "30", unit: "30.12")      // the reader leaves chapter 30
        for event in [PlaybackLogic.PlaceEvent.background, .interruption, .headphonesOut, .pause, .tick, .load, .jump] {
            player(event)
        }
        XCTAssertEqual(continuePlace, ContinuePlace(chapter: "30", unit: "30.12"))
    }

    func testAPlayingPlayerWritesItsPlaceOnEveryEvent() {
        for event in [PlaybackLogic.PlaceEvent.tick, .pause, .interruption, .headphonesOut, .streamFailed, .background,
                      .chapterEnded, .load, .jump] {
            XCTAssertTrue(PlaybackLogic.writesPlace(on: event, isPlaying: true))
        }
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
