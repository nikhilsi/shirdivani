import XCTest
@testable import ShirdiVaniCore

/// Spec 3.5, 3.6, step 8 (#684): the parayan schedules (the splits, today, slipped days, Mark read, the end of a
/// day), the places a play may move, and where a random passage may start.
final class ParayanLogicTests: XCTestCase {

    /// The book's 48 readings in order, as data/app/index.json has them.
    private let book: [String] = {
        var keys = (1...50).map(String.init).filter { !["16", "17", "18", "19", "43", "44"].contains($0) }
        keys.insert("16-17", at: 15)
        keys.insert("18-19", at: 16)
        keys.insert("43-44", at: 40)
        keys.append("E")
        return keys
    }()

    private func keys(_ range: ClosedRange<Int>) -> [String] { range.map(String.init) }

    private func parayan(_ schedule: ParayanSchedule, done: Int = 0, start: String = "2026-12-01") -> Parayan {
        Parayan(id: "p1", schedule: schedule, start: start, daysDone: done)
    }

    // MARK: The splits

    func testSaptahSplitsTheBookAsTheHindiEditionDoes() {
        let days = ParayanLogic.days(.saptah, order: book)
        XCTAssertEqual(days.map(\.number), Array(1...7))
        XCTAssertEqual(days[0].keys, keys(1...6))
        XCTAssertEqual(days[1].keys, keys(7...13))
        XCTAssertEqual(days[2].keys, ["14", "15", "16-17", "18-19", "20", "21", "22"])      // both joined pairs on day 3
        XCTAssertEqual(days[3].keys, keys(23...28))
        XCTAssertEqual(days[4].keys, keys(29...35))
        XCTAssertEqual(days[5].keys, keys(36...42))
        XCTAssertEqual(days[6].keys, ["43-44"] + keys(45...50) + ["E"])                      // the Epilogue ends day 7
    }

    func testEverySaptahReadingIsOnExactlyOneDay() {
        XCTAssertEqual(ParayanLogic.days(.saptah, order: book).flatMap(\.keys), book)
    }

    func testThursdayToThursdayIsTheSevenDaysThenTheEpilogueAgain() {
        let saptah = ParayanLogic.days(.saptah, order: book)
        let thursday = ParayanLogic.days(.thursday, order: book)
        XCTAssertEqual(thursday.count, 8)
        XCTAssertEqual(Array(thursday.prefix(7)), saptah)
        XCTAssertEqual(thursday[7], ParayanDay(number: 8, keys: ["E"]))
    }

    func testAChapterADayRunsFortyEightDays() {
        let days = ParayanLogic.days(.daily, order: book)
        XCTAssertEqual(days.count, 48)
        XCTAssertEqual(days.map(\.keys), book.map { [$0] })
        XCTAssertEqual(days[15].keys, ["16-17"])
        XCTAssertEqual(days.last, ParayanDay(number: 48, keys: ["E"]))
    }

    // MARK: Today, Mark read and the end of a day

    func testTodayIsTheFirstDayNotDone() {
        let days = ParayanLogic.days(.saptah, order: book)
        XCTAssertEqual(ParayanLogic.today(parayan(.saptah), days: days)?.number, 1)
        XCTAssertEqual(ParayanLogic.today(parayan(.saptah, done: 2), days: days)?.number, 3)
        XCTAssertNil(ParayanLogic.today(parayan(.saptah, done: 7), days: days), "every day is done")
    }

    /// A slipped day loses nothing: today goes by the days done, not the date. Each day keeps its own date.
    func testASlippedDayOnlyShowsItsDate() throws {
        let calendar = gregorian("America/Los_Angeles")
        let started = parayan(.saptah, done: 2, start: "2026-11-20")      // eleven days ago on Dec 1, two days done
        let days = ParayanLogic.days(.saptah, order: book)
        XCTAssertEqual(ParayanLogic.today(started, days: days)?.number, 3)
        let day3 = try XCTUnwrap(ParayanLogic.date(ofDay: 3, start: started.start, calendar: calendar))
        XCTAssertEqual(ParayanLogic.dayString(day3, calendar: calendar), "2026-11-22")
    }

    /// Day 8 of Thursday to Thursday is a week after the start, however many days slipped.
    /// "Today:" heads today's readings only on that day's own date (finding 5).
    func testTodayIsSaidOnlyOnTheDaysOwnDate() throws {
        let calendar = gregorian("America/Los_Angeles")
        let tuesday = try XCTUnwrap(ParayanLogic.date(ofDay: 1, start: "2026-12-01", calendar: calendar))
        XCTAssertTrue(ParayanLogic.isOnItsDate(day: 3, start: "2026-11-29", now: tuesday, calendar: calendar), "on time")
        XCTAssertFalse(ParayanLogic.isOnItsDate(day: 8, start: "2026-11-26", now: tuesday, calendar: calendar),
                       "Thursday to Thursday's day 8 is Thursday, Dec 3")
        XCTAssertFalse(ParayanLogic.isOnItsDate(day: 1, start: "2026-12-03", now: tuesday, calendar: calendar), "a future start")
        XCTAssertFalse(ParayanLogic.isOnItsDate(day: 3, start: "2026-11-25", now: tuesday, calendar: calendar), "a slipped day")
        XCTAssertFalse(ParayanLogic.isOnItsDate(day: 1, start: "not a date", now: tuesday, calendar: calendar))
        let lateEvening = try XCTUnwrap(calendar.date(bySettingHour: 23, minute: 59, second: 0, of: tuesday))
        XCTAssertTrue(ParayanLogic.isOnItsDate(day: 1, start: "2026-12-01", now: lateEvening, calendar: calendar))
    }

    func testThursdayDayEightIsTheNextThursday() throws {
        let calendar = gregorian("America/Los_Angeles")
        let day8 = try XCTUnwrap(ParayanLogic.date(ofDay: 8, start: "2026-12-03", calendar: calendar))
        XCTAssertEqual(ParayanLogic.dayString(day8, calendar: calendar), "2026-12-10")
        XCTAssertTrue(ParayanLogic.isThursday(day8, calendar: calendar))
    }

    func testDatesCountWholeDaysAcrossAClockChange() throws {
        let calendar = gregorian("America/Los_Angeles")
        // Daylight saving ended on Nov 1, 2026 in Los Angeles.
        let day2 = try XCTUnwrap(ParayanLogic.date(ofDay: 2, start: "2026-10-31", calendar: calendar))
        XCTAssertEqual(ParayanLogic.dayString(day2, calendar: calendar), "2026-11-01")
        let day3 = try XCTUnwrap(ParayanLogic.date(ofDay: 3, start: "2026-10-31", calendar: calendar))
        XCTAssertEqual(ParayanLogic.dayString(day3, calendar: calendar), "2026-11-02")
        XCTAssertNil(ParayanLogic.date(ofDay: 1, start: "not a day", calendar: calendar))
    }

    func testMarkReadFinishesTodayAndStopsAtTheEnd() {
        let days = ParayanLogic.days(.thursday, order: book)
        var p = parayan(.thursday, done: 6)
        p = ParayanLogic.markRead(p, days: days)
        XCTAssertEqual(p.daysDone, 7)
        XCTAssertEqual(ParayanLogic.today(p, days: days)?.keys, ["E"])
        p = ParayanLogic.markRead(p, days: days)
        XCTAssertEqual(p.daysDone, 8)
        XCTAssertEqual(ParayanLogic.markRead(p, days: days), p, "nothing past the last day")
    }

    func testADayIsDoneWhenItsLastReadingEnds() {
        let days = ParayanLogic.days(.saptah, order: book)
        let p = parayan(.saptah, done: 2)                                      // today is day 3, ending with 22
        XCTAssertEqual(ParayanLogic.dayEnded(p, lastChapter: "22", days: days).daysDone, 3)
    }

    func testAPlayEndingAnywhereElseFinishesNothing() {
        let days = ParayanLogic.days(.saptah, order: book)
        let p = parayan(.saptah, done: 2)
        XCTAssertEqual(ParayanLogic.dayEnded(p, lastChapter: "18-19", days: days), p, "the middle of the day")
        XCTAssertEqual(ParayanLogic.dayEnded(p, lastChapter: "13", days: days), p, "yesterday's last, marked read meanwhile")
    }

    /// Thursday to Thursday: day 7 and day 8 both end with the Epilogue. Each end finishes the day it played for,
    /// once.
    func testTheEpilogueEndsDaySevenThenDayEight() {
        let days = ParayanLogic.days(.thursday, order: book)
        var p = parayan(.thursday, done: 6)
        p = ParayanLogic.dayEnded(p, lastChapter: "E", days: days)
        XCTAssertEqual(p.daysDone, 7)
        p = ParayanLogic.dayEnded(p, lastChapter: "E", days: days)
        XCTAssertEqual(p.daysDone, 8)
        XCTAssertEqual(ParayanLogic.dayEnded(p, lastChapter: "E", days: days), p)
    }

    // MARK: What a play runs through

    func testAParayanPlayRunsThroughTodayOnly() {
        let p = parayan(.saptah, done: 1)
        XCTAssertEqual(ParayanLogic.playOrder(for: .parayan("p1"), parayan: p, book: book), keys(7...13))
        XCTAssertEqual(PlaybackLogic.playlist(from: "10", order: keys(7...13), voices: [voice]).map(\.key), keys(10...13),
                       "from the reading chosen to the end of the day")
    }

    func testOtherPlaysRunToTheEndOfTheBook() {
        let p = parayan(.saptah, done: 1)
        XCTAssertEqual(ParayanLogic.playOrder(for: .continueReading, parayan: p, book: book), book)
        XCTAssertEqual(ParayanLogic.playOrder(for: .nowhere, parayan: p, book: book), book)
    }

    func testAStoppedOrFinishedParayanPlaysNothing() {
        XCTAssertEqual(ParayanLogic.playOrder(for: .parayan("old"), parayan: parayan(.saptah), book: book), [])
        XCTAssertEqual(ParayanLogic.playOrder(for: .parayan("p1"), parayan: nil, book: book), [])
        XCTAssertEqual(ParayanLogic.playOrder(for: .parayan("p1"), parayan: parayan(.saptah, done: 7), book: book), [])
    }

    /// The day just finished on chapter 22 and its screen is still open: Play there plays 22 again, on through the
    /// book, moving no place.
    func testAReadingNoLongerTodaysPlaysAgainMovingNoPlace() {
        let p = parayan(.saptah, done: 3)                                      // today is day 4, 23 to 28
        let again = ParayanLogic.play(from: "22", target: .parayan("p1"), parayan: p, book: book)
        XCTAssertEqual(again.target, .nowhere)
        XCTAssertEqual(again.order, book)
        let today = ParayanLogic.play(from: "24", target: .parayan("p1"), parayan: p, book: book)
        XCTAssertEqual(today.target, .parayan("p1"))
        XCTAssertEqual(today.order, keys(23...28))
        XCTAssertEqual(ParayanLogic.play(from: "11", target: .continueReading, parayan: p, book: book).target, .continueReading)
    }

    // MARK: Finishing a day only from the parayan, and Undo (finding 3, Nikhil's option b)

    /// Chapter VI, day 1's last, played to its end: only the parayan's own play finishes the day. The chapter list
    /// (Continue), a random passage (nowhere) and a stopped parayan's play don't.
    func testADayIsDoneOnlyByTheParayansOwnPlay() {
        let p = parayan(.saptah)
        let days = ParayanLogic.days(.saptah, order: book)
        XCTAssertEqual(ParayanLogic.dayEnded(p, target: .parayan("p1"), lastChapter: "6", days: days).daysDone, 1)
        XCTAssertEqual(ParayanLogic.dayEnded(p, target: .continueReading, lastChapter: "6", days: days).daysDone, 0)
        XCTAssertEqual(ParayanLogic.dayEnded(p, target: .nowhere, lastChapter: "6", days: days).daysDone, 0)
        XCTAssertEqual(ParayanLogic.dayEnded(p, target: .parayan("old"), lastChapter: "6", days: days).daysDone, 0)
        XCTAssertEqual(ParayanLogic.dayEnded(p, target: .parayan("p1"), lastChapter: "5", days: days).daysDone, 0,
                       "not the day's last reading")
    }

    /// Undo after a day finished by playing: today is that day again, and Undo is offered on the day before.
    func testUndoAfterADayFinishedByPlaying() throws {
        let days = ParayanLogic.days(.saptah, order: book)
        let played = ParayanLogic.dayEnded(parayan(.saptah, done: 2), target: .parayan("p1"), lastChapter: "22", days: days)
        XCTAssertEqual(played.daysDone, 3)
        XCTAssertEqual(ParayanLogic.lastDayDone(played, days: days)?.number, 3)
        let undone = ParayanLogic.undoLastDay(played)
        XCTAssertEqual(undone.daysDone, 2)
        XCTAssertEqual(ParayanLogic.today(undone, days: days)?.number, 3)
        XCTAssertEqual(ParayanLogic.lastDayDone(undone, days: days)?.number, 2)
        XCTAssertEqual(undone.id, played.id, "the same parayan, so its place carries on")
    }

    /// Undo after Mark read, including on a finished parayan: the last day comes back as today.
    func testUndoAfterMarkRead() {
        let days = ParayanLogic.days(.thursday, order: book)
        let marked = ParayanLogic.markRead(parayan(.thursday, done: 7), days: days)
        XCTAssertEqual(marked.daysDone, 8)
        XCTAssertNil(ParayanLogic.today(marked, days: days), "every day is read")
        XCTAssertEqual(ParayanLogic.lastDayDone(marked, days: days)?.number, 8)
        let undone = ParayanLogic.undoLastDay(marked)
        XCTAssertEqual(ParayanLogic.today(undone, days: days)?.keys, ["E"], "day 8 is today again")
    }

    /// Undo never reaches past day 1: with no day done there's nothing to undo and nothing is offered.
    func testUndoStopsAtDayOne() {
        let days = ParayanLogic.days(.daily, order: book)
        let one = ParayanLogic.undoLastDay(parayan(.daily, done: 1))
        XCTAssertEqual(one.daysDone, 0)
        XCTAssertNil(ParayanLogic.lastDayDone(one, days: days))
        XCTAssertEqual(ParayanLogic.undoLastDay(one).daysDone, 0)
        XCTAssertEqual(ParayanLogic.today(one, days: days)?.number, 1)
    }

    // MARK: Which play a chapter screen controls (parayan review finding 1)

    private func controls(_ key: String, _ target: PlaybackLogic.PlaceTarget, loaded loadedKey: String?,
                          _ loadedTarget: PlaybackLogic.PlaceTarget, finished: Bool = false, parayan p: Parayan?) -> Bool {
        ParayanLogic.controlsLoadedPlay(key: key, target: target, loadedKey: loadedKey, loadedTarget: loadedTarget,
                                        finished: finished, parayan: p, book: book)
    }

    /// The same play from its own screen: yes. Another chapter: no.
    func testAScreenControlsItsOwnPlay() {
        let p = parayan(.saptah, done: 2)                                      // today is day 3, 14 to 22
        XCTAssertTrue(controls("11", .continueReading, loaded: "11", .continueReading, parayan: p))
        XCTAssertTrue(controls("14", .parayan("p1"), loaded: "14", .parayan("p1"), parayan: p))
        XCTAssertTrue(controls("20", .nowhere, loaded: "20", .nowhere, parayan: p), "a random passage's screen")
        XCTAssertFalse(controls("12", .continueReading, loaded: "11", .continueReading, parayan: p))
        XCTAssertFalse(controls("11", .continueReading, loaded: nil, .continueReading, parayan: p))
    }

    /// A Continue play paused in chapter I, then a saptah started and day 1's chapter I opened: Play there starts
    /// the parayan's own play, through day 1 only, not the Continue play on past chapter VI.
    func testAContinuePlayIsNotTheParayansPlayOfTheSameChapter() {
        let p = parayan(.saptah)
        XCTAssertFalse(controls("1", .parayan("p1"), loaded: "1", .continueReading, parayan: p))
        let own = ParayanLogic.play(from: "1", target: .parayan("p1"), parayan: p, book: book)
        XCTAssertEqual(own.target, .parayan("p1"))
        XCTAssertEqual(own.order, keys(1...6))
    }

    /// A parayan play loaded in chapter XIV, then XIV opened from the chapter list or the Continue row: Play there
    /// starts a Continue play, which runs on through the book and moves Continue (spec 3.4).
    func testAParayanPlayIsNotTheChapterListsPlay() {
        let p = parayan(.saptah, done: 2)
        XCTAssertFalse(controls("14", .continueReading, loaded: "14", .parayan("p1"), parayan: p))
        let own = ParayanLogic.play(from: "14", target: .continueReading, parayan: p, book: book)
        XCTAssertEqual(own.target, .continueReading)
        XCTAssertEqual(own.order, book)
    }

    /// Thursday to Thursday: the Epilogue paused on day 7, then Mark read. That play now writes no place, so on
    /// day 8 the Epilogue's Play starts day 8's own play, whose end finishes day 8.
    func testMarkReadOnDaySevenThenDayEightStartsItsOwnPlay() {
        var p = parayan(.thursday, done: 6)                                    // today is day 7
        XCTAssertTrue(controls("E", .parayan("p1"), loaded: "E", .parayan("p1"), parayan: p), "before Mark read")
        let days = ParayanLogic.days(.thursday, order: book)
        p = ParayanLogic.markRead(p, days: days)                               // today is day 8: the Epilogue
        let loadedTarget = ParayanLogic.detached(.parayan("p1"), from: "p1")
        XCTAssertEqual(loadedTarget, .nowhere)
        XCTAssertFalse(controls("E", .parayan("p1"), loaded: "E", loadedTarget, parayan: p))
        let own = ParayanLogic.play(from: "E", target: .parayan("p1"), parayan: p, book: book)
        XCTAssertEqual(own.target, .parayan("p1"))
        XCTAssertEqual(own.order, ["E"])
        XCTAssertEqual(ParayanLogic.dayEnded(p, lastChapter: "E", days: days).daysDone, 8)
    }

    /// Day 1 ended by playing chapter VI to its end; its screen is still open. That finished play isn't the
    /// screen's to resume: Play starts VI again as a play that moves no place and finishes no day.
    func testPlayAfterADayEndedStartsAPlayThatMovesNoPlace() {
        let p = parayan(.saptah, done: 1)                                      // day 1 just ended on VI
        XCTAssertFalse(controls("6", .parayan("p1"), loaded: "6", .parayan("p1"), finished: true, parayan: p))
        let again = ParayanLogic.play(from: "6", target: .parayan("p1"), parayan: p, book: book)
        XCTAssertEqual(again.target, .nowhere)
        XCTAssertEqual(again.order, book)
        // A finished book's play isn't Continue's to resume either: Play starts the Epilogue afresh.
        XCTAssertFalse(controls("E", .continueReading, loaded: "E", .continueReading, finished: true, parayan: p))
    }

    /// Detaching touches only that parayan's play.
    func testDetachingLeavesOtherPlaysAlone() {
        XCTAssertEqual(ParayanLogic.detached(.parayan("p1"), from: "p1"), .nowhere)
        XCTAssertEqual(ParayanLogic.detached(.parayan("old"), from: "p1"), .parayan("old"))
        XCTAssertEqual(ParayanLogic.detached(.continueReading, from: "p1"), .continueReading)
    }

    func testTodayPicksUpAtTheParayansPlaceOnlyInsideToday() {
        let today = ParayanDay(number: 2, keys: keys(7...13))
        let inside = ContinuePlace(chapter: "9", unit: "9.14", seconds: 80, voice: "saianand")
        XCTAssertEqual(ParayanLogic.todaysPlace(inside, today: today), inside)
        XCTAssertNil(ParayanLogic.todaysPlace(ContinuePlace(chapter: "6", unit: "6.40"), today: today))
        XCTAssertNil(ParayanLogic.todaysPlace(nil, today: today))
    }

    // MARK: Places (spec 3.4, 3.6)

    private let continueHere = ContinuePlace(chapter: "11", unit: "11.12", seconds: 30, voice: "saianand")
    private let parayanHere = ContinuePlace(chapter: "9", unit: "9.3", seconds: 12, voice: "saianand")

    private var places: PlaybackLogic.Places {
        PlaybackLogic.Places(continuePlace: continueHere, parayanPlaces: ["p1": parayanHere])
    }

    func testARandomPassageMovesNoPlace() {
        var p = places
        p.set(ContinuePlace(chapter: "30", unit: "30.8", seconds: 5, voice: "avani"), for: .nowhere)
        p.set(nil, for: .nowhere)
        XCTAssertEqual(p, places)
        XCTAssertNil(p.place(for: .nowhere))
    }

    func testAParayanPlayMovesOnlyItsOwnPlace() {
        var p = places
        let moved = ContinuePlace(chapter: "10", unit: "10.2", seconds: 4, voice: "saianand")
        p.set(moved, for: .parayan("p1"))
        XCTAssertEqual(p.continuePlace, continueHere)
        XCTAssertEqual(p.place(for: .parayan("p1")), moved)
    }

    func testDailyReadingMovesOnlyContinue() {
        var p = places
        let moved = ContinuePlace(chapter: "12", unit: "12.1")
        p.set(moved, for: .continueReading)
        XCTAssertEqual(p.continuePlace, moved)
        XCTAssertEqual(p.parayanPlaces, ["p1": parayanHere])
    }

    // MARK: Words

    func testADaysReadingsInWords() {
        let saptah = ParayanLogic.days(.saptah, order: book)
        XCTAssertEqual(ParayanLogic.chaptersLine(saptah[0].keys), "Chapters I to VI")
        XCTAssertEqual(ParayanLogic.chaptersLine(saptah[2].keys), "Chapters XIV to XXII")
        XCTAssertEqual(ParayanLogic.chaptersLine(saptah[6].keys), "Chapters XLIII to L and the Epilogue")
        XCTAssertEqual(ParayanLogic.chaptersLine(["E"]), "The Epilogue")
        XCTAssertEqual(ParayanLogic.chaptersLine(["11"]), "Chapter XI")
        XCTAssertEqual(ParayanLogic.chaptersLine(["16-17"]), "Chapters XVI & XVII")
        XCTAssertEqual(ParayanLogic.chaptersLine(["15", "16-17"]), "Chapters XV to XVII")
    }

    // MARK: Thursdays

    func testThursdaysOfferedFromATuesday() throws {
        let calendar = gregorian("America/Los_Angeles")
        let tuesday = try XCTUnwrap(ParayanLogic.date(ofDay: 1, start: "2026-12-01", calendar: calendar))
        let offered = ParayanLogic.thursdays(from: tuesday, calendar: calendar).map { ParayanLogic.dayString($0, calendar: calendar) }
        XCTAssertEqual(offered, ["2026-11-26", "2026-12-03", "2026-12-10", "2026-12-17", "2026-12-24"])
        let first = try XCTUnwrap(ParayanLogic.defaultThursday(from: tuesday, calendar: calendar))
        XCTAssertEqual(ParayanLogic.dayString(first, calendar: calendar), "2026-12-03", "the next Thursday")
    }

    func testOnAThursdayTodayIsOfferedFirst() throws {
        let calendar = gregorian("America/Los_Angeles")
        let thursday = try XCTUnwrap(ParayanLogic.date(ofDay: 1, start: "2026-12-03", calendar: calendar))
        let first = try XCTUnwrap(ParayanLogic.defaultThursday(from: thursday, calendar: calendar))
        XCTAssertEqual(ParayanLogic.dayString(first, calendar: calendar), "2026-12-03")
        XCTAssertEqual(ParayanLogic.thursdays(from: thursday, calendar: calendar).count, 5)
    }

    // MARK: The random passage

    /// A chapter with every kind of unit. Paragraph 4 starts with a dark sentence; 5 is a note; 7 is a one-line
    /// exchange, as chapter XXXIX has many of.
    private let chapter = Chapter(key: "11", order: 11, title: "Sadguru", chapterLine: "Chapter XI", units: [
        TextUnit(id: "11.1", kind: .title, paragraph: 0, text: "Chapter XI"),
        TextUnit(id: "11.2", kind: .summary, paragraph: 1, text: "Sai as Sagun Brahma"),
        TextUnit(id: "11.3", kind: .sentence, paragraph: 2, text: "Image, altar, fire, light, sun, water, Brahman are the seven objects of worship."),
        TextUnit(id: "11.4", kind: .sentence, paragraph: 2, text: "But Sadguru is better than all these."),
        TextUnit(id: "11.5", kind: .heading, paragraph: 3, text: "Dr. Pandit's Worship"),
        TextUnit(id: "11.6", kind: .sentence, paragraph: 4, text: "A dark first sentence."),
        TextUnit(id: "11.7", kind: .sentence, paragraph: 4, text: "A lit second sentence."),
        TextUnit(id: "11.8", kind: .note, paragraph: 5, text: "A note."),
        TextUnit(id: "11.9", kind: .sentence, paragraph: 6, text: "The last paragraph runs on long enough to stand alone as a passage here."),
        TextUnit(id: "11.10", kind: .sentence, paragraph: 7, text: "Nana - Yes."),
        TextUnit(id: "11.11", kind: .closing, paragraph: 8, text: "Bow to Shri Sai. Peace be to all."),
    ])

    func testARandomPassageStartsOnlyAtALitFirstSentenceOfABodyParagraph() {
        let entries = (1...11).map { n in
            TimingEntry(id: "11.\(n)", start: Double(n), end: Double(n + 1), passed: n != 6)
        }
        XCTAssertEqual(ParayanLogic.passageStarts(in: chapter, entries: entries), ["11.3", "11.9"],
                       "never the dark 11.6, the note, the closing, or the three-word exchange 11.10")
    }

    /// The word count is the whole paragraph's: a short first sentence in a long paragraph still starts one, and
    /// a paragraph of a few short sentences under 12 words in all doesn't (finding 6).
    func testAParagraphNeedsTwelveWordsToStartAPassage() {
        let short = Chapter(key: "39", order: 39, title: "Q", chapterLine: "Chapter XXXIX", units: [
            TextUnit(id: "39.1", kind: .sentence, paragraph: 1, text: "Baba - What word?"),
            TextUnit(id: "39.2", kind: .sentence, paragraph: 1, text: "Nana - The one you said."),
            TextUnit(id: "39.3", kind: .sentence, paragraph: 2, text: "Nana - Yes."),
            TextUnit(id: "39.4", kind: .sentence, paragraph: 2, text: "Then Baba explained the verse to him slowly, word by word, line by line."),
        ])
        let entries = (1...4).map { TimingEntry(id: "39.\($0)", start: Double($0), end: Double($0 + 1), passed: true) }
        XCTAssertEqual(ParayanLogic.passageMinimumWords, 12)
        XCTAssertEqual(ParayanLogic.passageStarts(in: short, entries: entries), ["39.3"],
                       "paragraph 1 has 9 words; paragraph 2 has 16, so its short first sentence starts it")
    }

    /// Without the internet, only readings whose recording is on the phone (finding 2).
    func testOfflineARandomPassageComesOnlyFromChaptersOnThePhone() {
        let onPhone: Set<String> = ["9", "16-17", "E"]
        XCTAssertEqual(ParayanLogic.passageReadings(book, online: true) { onPhone.contains($0) }, book)
        XCTAssertEqual(ParayanLogic.passageReadings(book, online: false) { onPhone.contains($0) }, ["9", "16-17", "E"])
        XCTAssertEqual(ParayanLogic.passageReadings(book, online: false) { _ in false }, [])
    }

    func testNoTimingsNoPassage() {
        XCTAssertEqual(ParayanLogic.passageStarts(in: chapter, entries: []), [])
        XCTAssertNil(ParayanLogic.passageParagraph(in: chapter, of: "11.3", entries: []))
    }

    // MARK: Where a random passage stops (spec 3.6; Nikhil, Dec 6)

    /// Back-to-back timings for `chapter`: unit n runs from n to n + 1 seconds, every one lit unless listed.
    private func timings(dark: Set<Int> = []) -> [TimingEntry] {
        (1...11).map { n in TimingEntry(id: "11.\(n)", start: Double(n), end: Double(n + 1), passed: !dark.contains(n)) }
    }

    /// The paragraph's last unit is lit: the play stops at its end, which is where the next block starts, and rests
    /// a moment before it, with that unit still lit and nothing after it.
    func testAPassageStopsAtTheEndOfItsParagraphsLastUnit() throws {
        let entries = timings()
        let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: chapter, of: "11.3", entries: entries))
        XCTAssertEqual(p.key, "11")
        XCTAssertEqual(p.units, ["11.3", "11.4"])
        XCTAssertEqual(p.stop, 5, "11.4's end, where the heading 11.5 starts")
        XCTAssertEqual(p.rest, 5 - ParayanLogic.passageRestMargin, accuracy: 1e-9)
        XCTAssertEqual(PlaybackLogic.litUnit(at: p.rest, in: entries), "11.4", "resting, the last sentence stays lit")
        XCTAssertEqual(PlaybackLogic.litUnit(at: p.stop, in: entries), "11.5", "at the stop itself the heading would light")
    }

    /// The last unit is dark: the play still reads it and stops at the end of its own span, not at the end of the
    /// last lit unit before it. Resting there, nothing is lit, and the unit playing is still the paragraph's.
    func testAPassageWhoseLastUnitIsDarkStopsAtThatUnitsEnd() throws {
        let entries = timings(dark: [4])
        let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: chapter, of: "11.3", entries: entries))
        XCTAssertEqual(p.stop, 5, "11.4's own end, not 11.3's (4)")
        XCTAssertNil(PlaybackLogic.litUnit(at: p.rest, in: entries))
        XCTAssertEqual(PlaybackLogic.playingUnit(at: p.rest, in: entries), "11.4")
    }

    /// A lit last unit followed by words the text doesn't have (a reader's own prayer) ends at its last word: the
    /// play stops there, not where the next unit starts.
    func testAPassageStopsBeforeWordsTheTextDoesntHave() throws {
        var entries = timings()
        entries[3] = TimingEntry(id: "11.4", start: 4, end: 4.6, passed: true)
        let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: chapter, of: "11.3", entries: entries))
        XCTAssertEqual(p.stop, 4.6, accuracy: 1e-9)
        XCTAssertEqual(PlaybackLogic.litUnit(at: p.rest, in: entries), "11.4")
    }

    /// The last body paragraph stops where the closing line starts: the closing line, and the next chapter after
    /// it, are never read.
    func testThePassageAtAChaptersEndStopsBeforeTheClosingLine() throws {
        let entries = timings()
        let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: chapter, of: "11.10", entries: entries))
        XCTAssertEqual(p.units, ["11.10"])
        XCTAssertEqual(p.stop, 11, "the closing line 11.11 starts at 11 and ends at 12")
        XCTAssertEqual(PlaybackLogic.playingUnit(at: p.rest, in: entries), "11.10")
    }

    /// A chapter of one paragraph and nothing after it: the stop is the end of its last unit, the end of what's
    /// timed in the recording. (Should a recording end before that, PlaybackService.itemEnded stops the play there;
    /// no passage in the built book comes within 2.6 seconds of its recording's end, so that path never runs today.)
    func testAOneParagraphChapterStopsAtItsEnd() throws {
        let one = Chapter(key: "E", order: 49, title: "Epilogue", chapterLine: "Epilogue", units: [
            TextUnit(id: "E.1", kind: .sentence, paragraph: 1, text: "The first sentence of the only paragraph."),
            TextUnit(id: "E.2", kind: .sentence, paragraph: 1, text: "The second."),
            TextUnit(id: "E.3", kind: .sentence, paragraph: 1, text: "The third and last."),
        ])
        let entries = [
            TimingEntry(id: "E.1", start: 0.5, end: 6, passed: true),
            TimingEntry(id: "E.2", start: 6, end: 9.25, passed: true),
            TimingEntry(id: "E.3", start: 9.25, end: 14.5, passed: true),
        ]
        let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: one, of: "E.1", entries: entries))
        XCTAssertEqual(p.units, ["E.1", "E.2", "E.3"])
        XCTAssertEqual(p.stop, 14.5)
        XCTAssertEqual(PlaybackLogic.litUnit(at: p.rest, in: entries), "E.3")
    }

    /// A last unit too short to hold the clock (the built book has units timed at no length at all): the clock
    /// rests in the unit before it, still inside the paragraph.
    func testAPassageRestsInsideItsParagraphWhenTheLastUnitHasNoLength() throws {
        var entries = timings()
        entries[2] = TimingEntry(id: "11.3", start: 3, end: 5, passed: true)
        entries[3] = TimingEntry(id: "11.4", start: 5, end: 5, passed: false)
        let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: chapter, of: "11.3", entries: entries))
        XCTAssertEqual(p.stop, 5)
        XCTAssertEqual(PlaybackLogic.playingUnit(at: p.rest, in: entries), "11.3")
    }

    /// A tap on the passage's screen: one of the paragraph's sentences keeps the stop, before or after it (Pause and
    /// Play keep it too); a sentence outside it, or the same unit ID in another chapter, ends it. A dark sentence
    /// whose play starts at the next lit unit past the paragraph's end counts as outside.
    func testATapInsideThePassagesParagraphKeepsItsStop() throws {
        let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: chapter, of: "11.3", entries: timings()))
        XCTAssertTrue(ParayanLogic.tapKeepsPassage(p, key: "11", unit: "11.3", start: 3), "its first sentence")
        XCTAssertTrue(ParayanLogic.tapKeepsPassage(p, key: "11", unit: "11.4", start: 4), "its last sentence")
        XCTAssertFalse(ParayanLogic.tapKeepsPassage(p, key: "11", unit: "11.7", start: 7), "a sentence in a later paragraph")
        XCTAssertFalse(ParayanLogic.tapKeepsPassage(p, key: "12", unit: "11.4", start: 4), "another chapter")
        XCTAssertFalse(ParayanLogic.tapKeepsPassage(p, key: "11", unit: "11.4", start: 5),
                       "its dark last sentence, played from the next lit unit at the stop")
    }

    /// Any unit of the paragraph names the same paragraph (a tap inside it); a unit not in the chapter, none.
    func testAnyUnitOfTheParagraphGivesTheSameStop() {
        let entries = timings()
        XCTAssertEqual(ParayanLogic.passageParagraph(in: chapter, of: "11.4", entries: entries),
                       ParayanLogic.passageParagraph(in: chapter, of: "11.3", entries: entries))
        XCTAssertNil(ParayanLogic.passageParagraph(in: chapter, of: "12.3", entries: entries))
    }

    /// The built book (data/app): in every voice's own readings, each start is the first unit of a body paragraph
    /// and lit, and its passage stops inside the recording and rests on a unit of its own paragraph, so nothing
    /// after it lights; and in the default voice with its fill-ins, as Random passage picks, every reading has places
    /// to start. Skips when data/app isn't built.
    func testRandomPassageStartsInTheBuiltBook() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let dir = url.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("voices.json").path) else {
            throw XCTSkip("data/app isn't built. Run scripts/build_app_data.py first.")
        }
        let index = try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
        let catalog = try DataFile.decode(VoiceCatalog.self, at: dir.appendingPathComponent("voices.json"))
        XCTAssertEqual(index.chapters.map(\.key), book)
        let fallback = catalog.fallbackOrder(chosen: catalog.defaultVoiceEntry)
        var total = 0
        var stops = 0
        for summary in index.chapters {
            let chapter = try DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(summary.key).json"))
            let firstOfParagraph = Dictionary(chapter.units.map { ($0.paragraph, $0.id) }, uniquingKeysWith: { first, _ in first })
            let kinds = Dictionary(uniqueKeysWithValues: chapter.units.map { ($0.id, $0.kind) })
            for voice in catalog.voices where voice.readings[summary.key] != nil {
                let entries = try DataFile.decode(ChapterTimings.self, at: dir.appendingPathComponent("timings/\(voice.id)/\(summary.key).json")).entries
                let lit = Set(entries.filter(\.passed).map(\.id))
                let seconds = try XCTUnwrap(voice.readings[summary.key]?.seconds)
                for id in ParayanLogic.passageStarts(in: chapter, entries: entries) {
                    XCTAssertEqual(kinds[id], .sentence, "\(voice.id) \(id)")
                    XCTAssertTrue(firstOfParagraph.values.contains(id), "\(voice.id) \(id) is mid-paragraph")
                    XCTAssertTrue(lit.contains(id), "\(voice.id) \(id) is dark")
                    // Where it stops (spec 3.6).
                    let p = try XCTUnwrap(ParayanLogic.passageParagraph(in: chapter, of: id, entries: entries), "\(voice.id) \(id)")
                    XCTAssertLessThan(p.stop, seconds, "\(voice.id) \(id) stops inside the recording")
                    XCTAssertGreaterThan(p.rest, try XCTUnwrap(PlaybackLogic.startTime(fromUnit: id, in: entries)), "\(voice.id) \(id)")
                    let resting = PlaybackLogic.playingUnit(at: p.rest, in: entries)
                    XCTAssertTrue(resting.map(p.units.contains) == true, "\(voice.id) \(id) rests on \(resting ?? "-")")
                    if let litThen = PlaybackLogic.litUnit(at: p.rest, in: entries) {
                        XCTAssertTrue(p.units.contains(litThen), "\(voice.id) \(id) rests with \(litThen) lit")
                    }
                    stops += 1
                }
            }
            let playing = try XCTUnwrap(PlaybackLogic.voice(for: summary.key, in: fallback), summary.key)
            let entries = try DataFile.decode(ChapterTimings.self, at: dir.appendingPathComponent("timings/\(playing.id)/\(summary.key).json")).entries
            let starts = ParayanLogic.passageStarts(in: chapter, entries: entries)
            XCTAssertFalse(starts.isEmpty, "\(summary.key) has nowhere to start in \(playing.id)")
            total += starts.count
        }
        XCTAssertGreaterThan(total, 500)
        XCTAssertGreaterThan(stops, 3000, "every voice's passages")
    }

    // MARK: Helpers

    private let voice = Voice(id: "v", name: "V",
                              readings: Dictionary(uniqueKeysWithValues: (1...50).map { ("\($0)", AudioFile(file: "v/\($0).m4a", seconds: 600, bytes: 1)) }),
                              leftOut: nil)

    private func gregorian(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }
}
