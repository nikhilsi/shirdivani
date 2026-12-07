import XCTest
@testable import ShirdiVaniCore

/// Family voices (#694, docs/family-voice-spec.md): the index (numbers never reused, replace, remove), the fallback
/// with a family voice, and the timing state machine (saved, timing, timed, failed, retried at launch).
final class FamilyVoiceLogicTests: XCTestCase {

    private let day = Date(timeIntervalSince1970: 1_796_000_000)

    /// Adds a recording, failing the test when it can't be added.
    private func add(_ index: FamilyIndex, _ name: String, _ chapter: String, line: String = "Chapter XI",
                     taken: Set<Int> = []) throws -> (index: FamilyIndex, recording: FamilyRecording, replaced: [FamilyRecording]) {
        try XCTUnwrap(FamilyVoiceLogic.adding(index, name: name, chapter: chapter, chapterLine: line, seconds: 785, bytes: 6_300_000,
                                              added: day, taken: taken))
    }

    // MARK: The index

    func testTheFirstRecordingMakesVoiceOneAndRecordingOne() throws {
        let a = try add(FamilyIndex(), "  Mataji ", "11")
        XCTAssertEqual(a.index.voices, [FamilyVoiceName(number: 1, name: "Mataji")], "the name is tidied")
        XCTAssertEqual(a.recording.number, 1)
        XCTAssertEqual(a.recording.voice, 1)
        XCTAssertEqual(a.recording.timing, .saved, "saved before its timing")
        XCTAssertEqual(a.recording.file, "1/Mataji, Chapter XI.m4a", "its own folder, a file named for sharing")
        XCTAssertEqual(a.index.nextVoice, 2)
        XCTAssertEqual(a.index.nextRecording, 2)
        XCTAssertTrue(a.replaced.isEmpty)
    }

    func testOnePersonIsOneVoiceAcrossChaptersInAnyCapitals() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let b = try add(a.index, "mataji", "23", line: "Chapter XXIII")
        XCTAssertEqual(b.recording.voice, 1, "\"mataji\" joins Mataji")
        XCTAssertEqual(b.recording.file, "2/Mataji, Chapter XXIII.m4a", "under the name first given")
        XCTAssertEqual(b.index.voices.count, 1)
        XCTAssertEqual(b.index.recordings.count, 2)
        XCTAssertTrue(b.replaced.isEmpty, "another chapter replaces nothing")
        let c = try add(b.index, "Papaji", "11")
        XCTAssertEqual(c.recording.voice, 2, "another person is another voice")
        XCTAssertEqual(c.index.recordings.count, 3, "two people can read the same chapter")
    }

    func testTheSamePersonAndChapterReplacesTheFirstRecording() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        XCTAssertEqual(FamilyVoiceLogic.recording(named: "MATAJI", chapter: "11", in: a.index)?.number, 1,
                       "the screen can ask before replacing")
        XCTAssertNil(FamilyVoiceLogic.recording(named: "Mataji", chapter: "23", in: a.index))
        let b = try add(a.index, "Mataji", "11")
        XCTAssertEqual(b.replaced.map(\.number), [1], "the first recording is the one replaced")
        XCTAssertEqual(b.index.recordings.map(\.number), [2], "only the new one is listed")
        XCTAssertEqual(b.recording.voice, 1, "the voice stays the same")
        XCTAssertEqual(b.index.voices.count, 1)
    }

    func testNumbersAreNeverReusedAfterARemoveOrAReplace() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let removed = try XCTUnwrap(FamilyVoiceLogic.removing(a.index, recording: 1))
        XCTAssertTrue(removed.voices.isEmpty, "a voice goes with its last recording")
        XCTAssertEqual(removed.nextVoice, 2)
        XCTAssertEqual(removed.nextRecording, 2)
        let again = try add(removed, "Mataji", "11")
        XCTAssertEqual(again.recording.number, 2, "recording 1 isn't used again")
        XCTAssertEqual(again.recording.voice, 2, "voice 1 isn't used again, so a choice of family-1 can't point at her")
        let replaced = try add(again.index, "Mataji", "11")
        XCTAssertEqual(replaced.recording.number, 3)
        XCTAssertEqual(replaced.index.nextRecording, 4)
    }

    func testRemovingOneOfAVoicesRecordingsKeepsTheVoice() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let b = try add(a.index, "Mataji", "23", line: "Chapter XXIII")
        let removed = try XCTUnwrap(FamilyVoiceLogic.removing(b.index, recording: 1))
        XCTAssertEqual(removed.voices.map(\.name), ["Mataji"])
        XCTAssertEqual(removed.recordings.map(\.chapter), ["23"])
        XCTAssertNil(FamilyVoiceLogic.removing(removed, recording: 1), "nothing to remove twice")
    }

    func testAnEmptyNameAddsNothing() {
        XCTAssertNil(FamilyVoiceLogic.adding(FamilyIndex(), name: "  \n ", chapter: "11", chapterLine: "Chapter XI",
                                             seconds: 1, bytes: 1, added: day))
    }

    func testAFolderAlreadyOnThePhoneIsNeverTaken() throws {
        // A save cut off before its index was written leaves folder 1; a lost index starts again at 1.
        let a = try add(FamilyIndex(), "Mataji", "11", taken: [1, 2])
        XCTAssertEqual(a.recording.number, 3)
        XCTAssertEqual(a.index.nextRecording, 4)
        let settled = FamilyVoiceLogic.settled(FamilyIndex(), folders: [4, 9])
        XCTAssertEqual(settled.nextRecording, 10, "past every folder on the phone")
        XCTAssertEqual(FamilyVoiceLogic.settled(a.index, folders: []).nextRecording, 4, "never goes back")
        XCTAssertEqual(FamilyVoiceLogic.settled(a.index, folders: []).nextVoice, 2)
    }

    func testAFileNameIsSafeAndReadsWell() {
        XCTAssertEqual(FamilyVoiceLogic.fileName(name: "Ma/ta:ji", chapterLine: "Chapters XVI & XVII"), "Ma-ta-ji, Chapters XVI & XVII.m4a")
        XCTAssertEqual(FamilyVoiceLogic.fileName(name: "..hidden", chapterLine: "Epilogue"), "hidden, Epilogue.m4a")
        XCTAssertEqual(FamilyVoiceLogic.fileName(name: String(repeating: "a", count: 200), chapterLine: "Chapter I").count,
                       60 + ", Chapter I.m4a".count, "a long name is cut short")
    }

    func testTheIndexSurvivesSavingAndLoading() throws {
        let a = try add(try add(FamilyIndex(), "Mataji", "11").index, "Papaji", "E", line: "Epilogue")
        let data = try JSONEncoder().encode(a.index)
        XCTAssertEqual(try JSONDecoder().decode(FamilyIndex.self, from: data), a.index)
    }

    func testRowsAreByVoiceThenChapterInBookOrder() throws {
        var index = FamilyIndex()
        for (name, key) in [("Mataji", "23"), ("Papaji", "2"), ("Mataji", "16-17"), ("Mataji", "E")] {
            index = try add(index, name, key).index
        }
        let rows = FamilyVoiceLogic.rows(index, order: ["1", "2", "16-17", "23", "E"])
        XCTAssertEqual(rows.map { "\($0.voice):\($0.chapter)" }, ["1:16-17", "1:23", "1:E", "2:2"])
    }

    // MARK: The voices and the fallback (F6)

    private func catalogVoice(_ id: String, lacking: [String] = []) -> Voice {
        let keys = ["1", "2", "6", "8", "11", "20", "E"].filter { !lacking.contains($0) }
        return Voice(id: id, name: id, readings: Dictionary(uniqueKeysWithValues: keys.map { ($0, AudioFile(file: "\(id)/\($0).m4a", seconds: 600, bytes: 10)) }),
                     leftOut: nil)
    }

    private var catalog: VoiceCatalog {
        VoiceCatalog(baseUrl: "https://audio.shirdivani.app/", defaultVoice: "saianand", backupVoice: "avani",
                     voices: [catalogVoice("saianand", lacking: ["6", "8", "20"]), catalogVoice("avani")])
    }

    func testAFamilyVoiceIsAVoiceWithItsChaptersFromThePhone() throws {
        let index = try add(try add(FamilyIndex(), "Mataji", "11").index, "Mataji", "E", line: "Epilogue").index
        let voices = FamilyVoiceLogic.voices(index)
        XCTAssertEqual(voices.map(\.id), ["family-1"])
        XCTAssertEqual(voices.first?.name, "Mataji")
        XCTAssertEqual(voices.first?.readings["11"]?.file, "family:1/Mataji, Chapter XI.m4a")
        XCTAssertEqual(voices.first?.readings["E"]?.seconds, 785)
        XCTAssertTrue(FamilyVoiceLogic.isFamilyFile(voices.first?.readings["11"]?.file ?? ""))
        XCTAssertEqual(FamilyVoiceLogic.path(ofFile: "family:1/Mataji, Chapter XI.m4a"), "1/Mataji, Chapter XI.m4a")
        XCTAssertNil(FamilyVoiceLogic.path(ofFile: "avani/11.m4a"), "a server path isn't a family file")
        XCTAssertEqual(FamilyVoiceLogic.number(ofVoice: "family-12"), 12)
        XCTAssertFalse(FamilyVoiceLogic.isFamilyVoice("saianand"))
    }

    func testFamilyVoicesComeAfterTheCatalogsAndKeepItsDefaultAndBackup() throws {
        let index = try add(FamilyIndex(), "Mataji", "11").index
        let merged = catalog.adding(FamilyVoiceLogic.voices(index))
        XCTAssertEqual(merged.voices.map(\.id), ["saianand", "avani", "family-1"])
        XCTAssertEqual(merged.defaultVoiceEntry?.id, "saianand")
        XCTAssertEqual(merged.backupVoiceEntry?.id, "avani")
        XCTAssertEqual(merged.baseUrl, catalog.baseUrl)
    }

    func testAChapterAFamilyVoiceLacksPlaysInTheDefaultThenTheBackup() throws {
        let index = try add(FamilyIndex(), "Mataji", "11").index
        let merged = catalog.adding(FamilyVoiceLogic.voices(index))
        let mataji = try XCTUnwrap(merged.voice("family-1"))
        let order = merged.fallbackOrder(chosen: mataji)
        XCTAssertEqual(order.map(\.id), ["family-1", "saianand", "avani"])
        let playlist = PlaybackLogic.playlist(from: "6", order: ["1", "2", "6", "8", "11", "20", "E"], voices: order)
        XCTAssertEqual(playlist.map { "\($0.key):\($0.voice.id)" },
                       ["6:avani", "8:avani", "11:family-1", "20:avani", "E:saianand"],
                       "her chapter in her voice; the rest as the default's fallback plays them")
        XCTAssertEqual(merged.fillIns(for: mataji, order: ["1", "6", "11"]).map(\.voice.id), ["saianand", "avani"])
    }

    func testAPlaceSavedInAFamilyVoiceResumesByUnitInAnother() {
        let place = ContinuePlace(chapter: "11", unit: "11.4", seconds: 300, voice: "family-1")
        let entries = [TimingEntry(id: "11.3", start: 10, end: 14, passed: true), TimingEntry(id: "11.4", start: 14, end: 20, passed: true)]
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "saianand"), 14, "by its unit")
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: entries, voice: "family-1"), 300, "by its seconds in her voice")
        XCTAssertEqual(PlaybackLogic.resumeTime(place: place, entries: [], voice: "family-2"), 0,
                       "a voice not yet timed starts at the top")
    }

    func testAReplacedOrRemovedRecordingsPlacesPickUpByUnit() {
        // Mataji's chapter XI was at 703.8 s; a shorter recording replaced it. Kept, the seconds sought past its end
        // (family voices review, S1).
        var places = PlaybackLogic.Places(
            continuePlace: ContinuePlace(chapter: "11", unit: "11.92", seconds: 703.8, voice: "family-1"),
            parayanPlaces: ["p": ContinuePlace(chapter: "11", unit: "11.40", seconds: 300, voice: "family-1"),
                            "q": ContinuePlace(chapter: "12", unit: "12.3", seconds: 30, voice: "family-1"),
                            "r": ContinuePlace(chapter: "11", unit: "11.5", seconds: 40, voice: "saianand")])
        places.forgetSeconds(voice: "family-1", chapter: "11")
        XCTAssertEqual(places.continuePlace, ContinuePlace(chapter: "11", unit: "11.92", seconds: nil, voice: "family-1"))
        XCTAssertNil(places.parayanPlaces["p"]?.seconds)
        XCTAssertEqual(places.parayanPlaces["p"]?.unit, "11.40", "the unit stays")
        XCTAssertEqual(places.parayanPlaces["q"]?.seconds, 30, "her other chapter keeps its seconds")
        XCTAssertEqual(places.parayanPlaces["r"]?.seconds, 40, "another voice's place keeps its seconds")
        let entries = [TimingEntry(id: "11.92", start: 500, end: 510, passed: true)]
        XCTAssertEqual(PlaybackLogic.resumeTime(place: places.continuePlace!, entries: entries, voice: "family-1"), 500,
                       "in her new recording, by unit")
    }

    // MARK: An index lost (review, S2)

    private let lines = ["11": "Chapter XI", "1": "Chapter I", "16-17": "Chapters XVI & XVII", "E": "Epilogue"]

    func testAFileNameGivesItsNameAndChapter() {
        XCTAssertEqual(FamilyVoiceLogic.nameAndChapter(fileName: "Mataji, Chapter XI.m4a", lines: lines)?.name, "Mataji")
        XCTAssertEqual(FamilyVoiceLogic.nameAndChapter(fileName: "Mataji, Chapter XI.m4a", lines: lines)?.chapter, "11")
        XCTAssertEqual(FamilyVoiceLogic.nameAndChapter(fileName: "Mataji, Chapter I.m4a", lines: lines)?.chapter, "1")
        XCTAssertEqual(FamilyVoiceLogic.nameAndChapter(fileName: "Ma, ji, Chapters XVI & XVII.m4a", lines: lines)?.name, "Ma, ji",
                       "a comma in the name stays")
        XCTAssertEqual(FamilyVoiceLogic.nameAndChapter(fileName: "Papaji, Epilogue.m4a", lines: lines)?.chapter, "E")
        XCTAssertNil(FamilyVoiceLogic.nameAndChapter(fileName: "Mataji, Chapter XCIX.m4a", lines: lines), "no such chapter")
        XCTAssertNil(FamilyVoiceLogic.nameAndChapter(fileName: ", Chapter XI.m4a", lines: lines), "no name")
        XCTAssertNil(FamilyVoiceLogic.nameAndChapter(fileName: "timing.json", lines: lines))
        let name = FamilyVoiceLogic.fileName(name: "Ma/ta:ji", chapterLine: "Chapter XI")
        XCTAssertEqual(FamilyVoiceLogic.nameAndChapter(fileName: name, lines: lines)?.name, "Ma-ta-ji", "a file the app named reads back")
    }

    func testALostIndexIsRebuiltFromTheFoldersWithNewVoiceNumbers() {
        let found = [
            FamilyVoiceLogic.Found(number: 2, fileName: "Mataji, Chapter XI.m4a", timedChapter: "11", lit: 101, total: 102,
                                   seconds: 785, bytes: 6_300_000, added: day),
            FamilyVoiceLogic.Found(number: 5, fileName: "mataji, Epilogue.m4a", seconds: 600, bytes: 4_800_000, added: day),
            FamilyVoiceLogic.Found(number: 4, fileName: "Papaji, Chapter I.m4a", seconds: 300, bytes: 2_400_000, added: day),
            FamilyVoiceLogic.Found(number: 7, fileName: "something.m4a", seconds: 1, bytes: 1, added: day),
        ]
        // The index was lost; voice numbers up to 3 were used before (kept outside the index).
        var start = FamilyIndex()
        start.nextVoice = 4
        let rebuilt = FamilyVoiceLogic.recovered(found, into: start, lines: lines)
        XCTAssertEqual(rebuilt.voices, [FamilyVoiceName(number: 4, name: "Mataji"), FamilyVoiceName(number: 5, name: "Papaji")],
                       "one person, one voice, numbered past every one used before")
        XCTAssertEqual(rebuilt.recordings.map(\.number), [2, 4, 5], "a file whose name can't be read stays unlisted")
        XCTAssertEqual(rebuilt.recordings.map(\.voice), [4, 5, 4])
        XCTAssertEqual(rebuilt.recordings[0].timing, .timed, "a timed one comes back timed")
        XCTAssertEqual(rebuilt.recordings[0].lit, 101)
        XCTAssertEqual(rebuilt.recordings[0].file, "2/Mataji, Chapter XI.m4a")
        XCTAssertEqual(rebuilt.recordings[2].timing, .saved, "the rest are timed at launch")
        XCTAssertEqual(rebuilt.recordings[2].chapter, "E")
        XCTAssertEqual(rebuilt.nextRecording, 6)
        XCTAssertEqual(rebuilt.nextVoice, 6)
        XCTAssertEqual(FamilyVoiceLogic.toTime(rebuilt).map(\.number), [4, 5])
    }

    func testRecordingsAlreadyListedArentAddedTwice() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let found = [FamilyVoiceLogic.Found(number: 1, fileName: "Mataji, Chapter XI.m4a", seconds: 785, bytes: 1, added: day),
                     FamilyVoiceLogic.Found(number: 3, fileName: "Mataji, Epilogue.m4a", seconds: 600, bytes: 1, added: day)]
        let rebuilt = FamilyVoiceLogic.recovered(found, into: a.index, lines: lines)
        XCTAssertEqual(rebuilt.recordings.map(\.number), [1, 3])
        XCTAssertEqual(rebuilt.recordings.map(\.voice), [1, 1], "her new-found chapter joins her voice")
        XCTAssertEqual(rebuilt.voices.count, 1)
    }

    // MARK: The timing state machine (F3)

    func testATimingGoesFromSavedToTimed() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let timing = try XCTUnwrap(FamilyVoiceLogic.startTiming(a.index, recording: 1))
        XCTAssertEqual(timing.recordings.first?.timing, .timing)
        XCTAssertNil(FamilyVoiceLogic.startTiming(timing, recording: 1), "it can't be timed twice at once")
        let timed = try XCTUnwrap(FamilyVoiceLogic.finishTiming(timing, recording: 1, lit: 101, total: 102))
        let r = try XCTUnwrap(timed.recordings.first)
        XCTAssertEqual(r.timing, .timed)
        XCTAssertEqual(r.lit, 101)
        XCTAssertEqual(r.total, 102)
        XCTAssertTrue(r.isTimed)
        XCTAssertNil(FamilyVoiceLogic.startTiming(timed, recording: 1), "a timed recording isn't timed again")
        XCTAssertTrue(FamilyVoiceLogic.toTime(FamilyVoiceLogic.atLaunch(timed)).isEmpty, "nor at the next launch")
    }

    func testAFailedTimingIsTriedAgainAtTheNextLaunch() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let failed = try XCTUnwrap(FamilyVoiceLogic.failTiming(try XCTUnwrap(FamilyVoiceLogic.startTiming(a.index, recording: 1)), recording: 1))
        XCTAssertEqual(failed.recordings.first?.timing, .failed)
        XCTAssertFalse(failed.recordings[0].isTimed, "it plays without the highlight")
        XCTAssertEqual(FamilyVoiceLogic.toTime(FamilyVoiceLogic.atLaunch(failed)).map(\.number), [1])
        XCTAssertNotNil(FamilyVoiceLogic.startTiming(failed, recording: 1), "and can start again")
    }

    func testATimingCutOffByTheAppClosingIsSavedAndTriedAgainAtLaunch() throws {
        let a = try add(try add(FamilyIndex(), "Mataji", "11").index, "Papaji", "11")
        let cut = try XCTUnwrap(FamilyVoiceLogic.startTiming(a.index, recording: 2))
        let launched = FamilyVoiceLogic.atLaunch(cut)
        XCTAssertEqual(launched.recordings.map(\.timing), [.saved, .saved])
        XCTAssertEqual(FamilyVoiceLogic.toTime(launched).map(\.number), [1, 2], "both, oldest first")
    }

    func testAStoppedTimingIsSavedAgain() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let stopped = try XCTUnwrap(FamilyVoiceLogic.stopTiming(try XCTUnwrap(FamilyVoiceLogic.startTiming(a.index, recording: 1)), recording: 1))
        XCTAssertEqual(stopped.recordings.first?.timing, .saved)
        XCTAssertNil(FamilyVoiceLogic.stopTiming(stopped, recording: 1), "only a timing under way stops")
    }

    func testATimingThatEndsAfterItsRecordingWasReplacedChangesNothing() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let timing = try XCTUnwrap(FamilyVoiceLogic.startTiming(a.index, recording: 1))
        let replaced = try add(timing, "Mataji", "11").index
        XCTAssertNil(FamilyVoiceLogic.finishTiming(replaced, recording: 1, lit: 50, total: 102))
        XCTAssertNil(FamilyVoiceLogic.failTiming(replaced, recording: 1))
        XCTAssertNil(FamilyVoiceLogic.finishTiming(a.index, recording: 1, lit: 50, total: 102), "only a timing under way finishes")
    }

    func testARecordingTimedWithNothingLitPlaysWithoutTheHighlight() throws {
        let a = try add(FamilyIndex(), "Mataji", "11")
        let timed = try XCTUnwrap(FamilyVoiceLogic.finishTiming(try XCTUnwrap(FamilyVoiceLogic.startTiming(a.index, recording: 1)),
                                                               recording: 1, lit: 0, total: 102))
        XCTAssertFalse(timed.recordings[0].isTimed)
    }

    func testTheSummaryCountsEveryUnitAndHalfIsTheBar() {
        let entries = [TimingEntry(id: "11.1", start: 0, end: 1, passed: true), TimingEntry(id: "11.2", start: 1, end: 2, passed: false),
                       TimingEntry(id: "11.3", start: 2, end: 3, passed: true)]
        XCTAssertEqual(FamilyVoiceLogic.summary(entries).lit, 2)
        XCTAssertEqual(FamilyVoiceLogic.summary(entries).total, 3)
        XCTAssertFalse(FamilyVoiceLogic.isFew(lit: 51, total: 102))
        XCTAssertFalse(FamilyVoiceLogic.isFew(lit: 1, total: 2))
        XCTAssertTrue(FamilyVoiceLogic.isFew(lit: 50, total: 102))
        XCTAssertTrue(FamilyVoiceLogic.isFew(lit: 0, total: 102))
    }

    func testATimingWrittenOnThePhoneReadsBackAsTheBundlesDo() throws {
        let timings = ChapterTimings(chapter: "11", entries: [TimingEntry(id: "11.1", start: 0.96, end: 2.1, passed: true, words: [1.74]),
                                                              TimingEntry(id: "11.2", start: 2.1, end: 4, passed: false)])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("family-timing-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try JSONEncoder().encode(timings).write(to: url)
        let read = try DataFile.decode(ChapterTimings.self, at: url)
        XCTAssertEqual(read.entries, timings.entries)
        XCTAssertFalse(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("\"words\":null"), "no words, no field")
    }
}
