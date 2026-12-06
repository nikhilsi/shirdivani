import Foundation

/// The parayan schedules and the random passage, in plain Swift so the test package compiles them (spec 3.5,
/// 3.6; step 8, #684). AppSettings keeps the parayan running; PlaybackService plays its days.

/// The three schedules (spec 3.5).
nonisolated enum ParayanSchedule: String, Codable, CaseIterable, Identifiable {
    /// Seven days, starting on any day, split as the Sansthan's Hindi edition splits the book.
    case saptah
    /// Eight days from a Thursday: the same seven days, then the Epilogue again on day 8.
    case thursday
    /// One reading a day: 48 days in English.
    case daily

    var id: String { rawValue }
}

/// A running parayan (spec 3.5): its schedule, its start day and how many days are done. Today is the first day
/// not done, and only today can be done (its last chapter plays to the end, or Mark read), so the days done are
/// always the first ones and a count says which. One parayan runs at a time.
nonisolated struct Parayan: Codable, Equatable {
    /// Its own ID, which keys its place in AppSettings.parayanPlaces. A parayan stopped and started again gets a
    /// new one, so it never picks up the old one's place.
    let id: String
    let schedule: ParayanSchedule
    /// The start day as "2026-12-03". The dates shown are counted from it, as a guide only.
    let start: String
    var daysDone: Int = 0
}

/// One day of a parayan: its number from 1 and the readings it holds, by key ("11", "16-17", "E").
nonisolated struct ParayanDay: Equatable, Identifiable {
    let number: Int
    let keys: [String]

    var id: Int { number }
}

/// Where a random passage starts: a chapter and the first sentence of one of its paragraphs (spec 3.6).
nonisolated struct PassageStart: Equatable, Hashable {
    let key: String
    let unit: String
}

/// The paragraph a random passage reads, and where its play stops (spec 3.6), in one voice's timings.
nonisolated struct PassageParagraph: Equatable {
    /// The chapter.
    let key: String
    /// The paragraph's units, in order.
    let units: [String]
    /// The end of the paragraph's last unit: the play stops here. A dark unit's end is the end of its own span.
    let stop: Double
    /// Where the clock rests once the play has stopped: a moment before `stop`, so the unit playing is still the
    /// paragraph's own and nothing after it lights. The next unit usually starts exactly at `stop`.
    let rest: Double
}

nonisolated enum ParayanLogic {

    // MARK: The days (spec 3.5)

    /// Where each saptah day starts, by the first chapter it reads: 1 to 6, 7 to 13, 14 to 22, 23 to 28, 29 to 35,
    /// 36 to 42, 43 to the end. The split is the Sansthan's Hindi edition's, applied to the English chapter numbers
    /// as given (spec 3.5).
    static let saptahStarts = [1, 7, 14, 23, 29, 36, 43]

    /// A schedule's days over the book's readings in order. A joined chapter goes by its first number, so 16-17
    /// and 18-19 fall on day 3 and 43-44 on day 7, and the Epilogue ends day 7. Thursday to Thursday adds day 8,
    /// the Epilogue again. A chapter a day gives each reading its own day.
    static func days(_ schedule: ParayanSchedule, order: [String]) -> [ParayanDay] {
        switch schedule {
        case .daily:
            return order.enumerated().map { ParayanDay(number: $0.offset + 1, keys: [$0.element]) }
        case .saptah, .thursday:
            var groups = Array(repeating: [String](), count: saptahStarts.count)
            for key in order {
                // The Epilogue has no number: it goes on the last day.
                let day = firstNumber(key).map { n in saptahStarts.lastIndex { $0 <= n } ?? 0 } ?? saptahStarts.count - 1
                groups[day].append(key)
            }
            var days = groups.enumerated().map { ParayanDay(number: $0.offset + 1, keys: $0.element) }
            if schedule == .thursday, order.contains("E") {
                days.append(ParayanDay(number: days.count + 1, keys: ["E"]))
            }
            return days
        }
    }

    /// The first chapter number in a key: 11 for "11", 16 for "16-17", nil for the Epilogue.
    static func firstNumber(_ key: String) -> Int? {
        key.split(separator: "-").first.flatMap { Int($0) }
    }

    /// Today: the first day not done, or nil when every day is done (spec 3.5). The date plays no part, so a
    /// slipped day loses nothing.
    static func today(_ parayan: Parayan, days: [ParayanDay]) -> ParayanDay? {
        days.indices.contains(parayan.daysDone) ? days[parayan.daysDone] : nil
    }

    /// Mark read: today is done (spec 3.5). Nothing changes once every day is done.
    static func markRead(_ parayan: Parayan, days: [ParayanDay]) -> Parayan {
        guard today(parayan, days: days) != nil else { return parayan }
        var p = parayan
        p.daysDone += 1
        return p
    }

    /// A parayan play reached its end on chapter `key`. Today is done when `key` is today's last chapter. Any
    /// other end (the day marked read meanwhile, so today has moved on) changes nothing, so a day is never
    /// counted twice.
    static func dayEnded(_ parayan: Parayan, lastChapter key: String, days: [ParayanDay]) -> Parayan {
        guard let today = today(parayan, days: days), today.keys.last == key else { return parayan }
        var p = parayan
        p.daysDone += 1
        return p
    }

    /// A play reached its end on chapter `key`. Today is done only when it was this parayan's own play, started
    /// from the parayan screen (its place target), and `key` is today's last reading. A play from the chapter list,
    /// Continue or a random passage never finishes a day (Nikhil, Dec 1: parayan review finding 3, option b).
    static func dayEnded(_ parayan: Parayan, target: PlaybackLogic.PlaceTarget, lastChapter key: String,
                         days: [ParayanDay]) -> Parayan {
        guard target == .parayan(parayan.id) else { return parayan }
        return dayEnded(parayan, lastChapter: key, days: days)
    }

    /// Undo: the most recent day done, by play or by Mark read, is not done any more, so today goes back one day.
    /// Nothing comes before day 1. The parayan's place is left as it is (finding 3, option b).
    static func undoLastDay(_ parayan: Parayan) -> Parayan {
        guard parayan.daysDone > 0 else { return parayan }
        var p = parayan
        p.daysDone -= 1
        return p
    }

    /// The most recent day done, which Undo marks unread; nil before any day is done.
    static func lastDayDone(_ parayan: Parayan, days: [ParayanDay]) -> ParayanDay? {
        days.indices.contains(parayan.daysDone - 1) ? days[parayan.daysDone - 1] : nil
    }

    /// The readings a play runs through (spec 3.3, 3.5). Any play runs on to the end of the book. A parayan's play
    /// runs through today's readings only, so it stops at the end of the day. A parayan that isn't the one running
    /// (stopped since) plays nothing.
    static func playOrder(for target: PlaybackLogic.PlaceTarget, parayan: Parayan?, book: [String]) -> [String] {
        guard case .parayan(let id) = target else { return book }
        guard let parayan, parayan.id == id, let today = today(parayan, days: days(parayan.schedule, order: book)) else { return [] }
        return today.keys
    }

    /// The place target and the readings for a play from `key`. A parayan's reading that isn't today's any more
    /// (its day just finished, or was marked read, while its screen stayed open) plays again as a play for no place
    /// does: on through the book, moving no place, and finishing no day.
    static func play(from key: String, target: PlaybackLogic.PlaceTarget, parayan: Parayan?,
                     book: [String]) -> (target: PlaybackLogic.PlaceTarget, order: [String]) {
        let order = playOrder(for: target, parayan: parayan, book: book)
        return order.contains(key) ? (target, order) : (.nowhere, book)
    }

    /// The play a chapter screen controls (parayan review finding 1). The play loaded is this screen's only when it
    /// is on this chapter, hasn't finished, and writes the place this screen's own play would write: the screen's
    /// target as `play(from:)` resolves it, so a parayan reading that isn't today's any more counts as a play that
    /// writes no place. Otherwise the screen's Play starts its own play, and the strip shows the other one. A
    /// Continue play paused in chapter I is not the parayan's play of chapter I, and a parayan play is not the
    /// chapter list's.
    static func controlsLoadedPlay(key: String, target: PlaybackLogic.PlaceTarget, loadedKey: String?,
                                   loadedTarget: PlaybackLogic.PlaceTarget, finished: Bool, parayan: Parayan?,
                                   book: [String]) -> Bool {
        guard let loadedKey, loadedKey == key, !finished else { return false }
        return play(from: key, target: target, parayan: parayan, book: book).target == loadedTarget
    }

    /// A play's place target once its parayan's day is marked read or the parayan stops: a play of that parayan
    /// carries on but writes no place and finishes no day; any other play is untouched.
    static func detached(_ target: PlaybackLogic.PlaceTarget, from id: String) -> PlaybackLogic.PlaceTarget {
        target == .parayan(id) ? .nowhere : target
    }

    /// Whether day `number` falls on `now`'s date, counted from the start day. Only then does the heading over
    /// today's readings say "Today:"; a slipped day, a future start or Thursday to Thursday's day 8 seen early
    /// shows its own date (parayan review finding 5).
    static func isOnItsDate(day number: Int, start: String, now: Date, calendar: Calendar = calendar) -> Bool {
        guard let date = date(ofDay: number, start: start, calendar: calendar) else { return false }
        return calendar.isDate(date, inSameDayAs: now)
    }

    /// Where today's reading picks up: the parayan's place when it's in one of today's readings, else nil, and today
    /// starts at the top of its first reading.
    static func todaysPlace(_ place: ContinuePlace?, today: ParayanDay) -> ContinuePlace? {
        guard let place, today.keys.contains(place.chapter) else { return nil }
        return place
    }

    // MARK: Words

    /// A day's readings in words, numbered as the chapter lines number them: "Chapters I to VI", "Chapters XLIII
    /// to L and the Epilogue", "Chapter XI", "Chapters XVI & XVII", "The Epilogue".
    static func chaptersLine(_ keys: [String]) -> String {
        let chapters = keys.filter { $0 != "E" }
        let hasEpilogue = keys.contains("E")
        guard let first = chapters.first, let last = chapters.last else {
            return hasEpilogue ? String(localized: "The Epilogue") : ""
        }
        let line: String
        if chapters.count == 1 {
            let numeral = PlaybackLogic.numeral(first)
            line = first.contains("-") ? String(localized: "Chapters \(numeral)") : String(localized: "Chapter \(numeral)")
        } else {
            let from = firstNumber(first).map(PlaybackLogic.roman) ?? first
            let to = last.split(separator: "-").last.flatMap { Int($0) }.map(PlaybackLogic.roman) ?? last
            line = String(localized: "Chapters \(from) to \(to)")
        }
        return hasEpilogue ? String(localized: "\(line) and the Epilogue") : line
    }

    // MARK: Dates (a guide only, spec 3.5)

    /// The calendar parayan dates are counted in: Gregorian, in the phone's time zone, so a weekday is always the
    /// same number (Thursday is 5) whatever calendar the phone shows.
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    /// A day as the parayan stores it: "2026-12-03".
    static func dayString(_ date: Date, calendar: Calendar = calendar) -> String {
        let d = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", d.year ?? 0, d.month ?? 0, d.day ?? 0)
    }

    /// The date of day `number` counted from the start day: the start is day 1. Nil when the start can't be read.
    static func date(ofDay number: Int, start: String, calendar: Calendar = calendar) -> Date? {
        let parts = start.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let first = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        else { return nil }
        return calendar.date(byAdding: .day, value: number - 1, to: first)
    }

    static func isThursday(_ date: Date, calendar: Calendar = calendar) -> Bool {
        calendar.component(.weekday, from: date) == 5
    }

    /// The start days offered for Thursday to Thursday: the last Thursday on or before `today` and the four after
    /// it, at noon so a change of clock never moves one to another day.
    static func thursdays(from today: Date, calendar: Calendar = calendar) -> [Date] {
        guard let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today) else { return [] }
        let back = (calendar.component(.weekday, from: noon) - 5 + 7) % 7
        guard let last = calendar.date(byAdding: .day, value: -back, to: noon) else { return [] }
        return (0..<5).compactMap { calendar.date(byAdding: .day, value: 7 * $0, to: last) }
    }

    /// The Thursday offered first: today when it's a Thursday, else the next one.
    static func defaultThursday(from today: Date, calendar: Calendar = calendar) -> Date? {
        let choices = thursdays(from: today, calendar: calendar)
        guard let first = choices.first else { return nil }
        return calendar.isDate(first, inSameDayAs: today) ? first : choices.dropFirst().first
    }

    // MARK: The random passage (spec 3.6)

    /// A paragraph needs at least this many words, across its sentences, to start a random passage, so a one-line
    /// exchange such as chapter XXXIX's "Nana - Yes." doesn't (parayan review finding 6). In the built book this
    /// leaves 622 of 659 starts, and every reading keeps some.
    static let passageMinimumWords = 12

    /// Where a random passage can start in a chapter: the first sentence of each body paragraph of at least
    /// `passageMinimumWords` words, when it is lit in `entries`, the timings of the voice that would play it. Never
    /// a heading, the summary, a note, the closing line, a dark first sentence, a paragraph too short to stand
    /// alone or the middle of a paragraph.
    static func passageStarts(in chapter: Chapter, entries: [TimingEntry]) -> [String] {
        let lit = Set(entries.lazy.filter(\.passed).map(\.id))
        var words: [Int: Int] = [:]
        for unit in chapter.units where unit.kind == .sentence {
            words[unit.paragraph, default: 0] += unit.text.split(whereSeparator: \.isWhitespace).count
        }
        var seen = Set<Int>()
        var starts: [String] = []
        for unit in chapter.units where seen.insert(unit.paragraph).inserted {
            if unit.kind == .sentence, lit.contains(unit.id), words[unit.paragraph, default: 0] >= passageMinimumWords {
                starts.append(unit.id)
            }
        }
        return starts
    }

    /// The readings a random passage may come from: every one, or without the internet only those whose recording,
    /// in the voice that would play it, is on the phone (parayan review finding 2; spec 5).
    static func passageReadings(_ book: [String], online: Bool, onPhone: (String) -> Bool) -> [String] {
        online ? book : book.filter(onPhone)
    }

    /// How far before its stop a random passage's clock rests once it has stopped. The shortest units in the
    /// built book run 0 to 0.05 seconds, so the clock may rest in the unit before the last one; it's still the
    /// paragraph's.
    static let passageRestMargin = 0.05

    /// The paragraph a random passage reads (the one `unit` is in) and where it stops (spec 3.6; Nikhil, Dec 6): at
    /// the end of the paragraph's last unit, lit or dark, in `entries`, the timings of the voice playing. So it never
    /// runs into the next paragraph, the closing line or the next chapter. Nil when `unit` isn't in the chapter or the
    /// timings lack the paragraph.
    static func passageParagraph(in chapter: Chapter, of unit: String, entries: [TimingEntry]) -> PassageParagraph? {
        guard let first = chapter.units.first(where: { $0.id == unit }) else { return nil }
        let units = chapter.units.filter { $0.paragraph == first.paragraph && $0.kind == first.kind }.map(\.id)
        guard let firstEntry = entries.first(where: { $0.id == units.first }),
              let lastEntry = entries.first(where: { $0.id == units.last }) else { return nil }
        let stop = max(lastEntry.start, lastEntry.end)
        return PassageParagraph(key: chapter.key, units: units, stop: stop,
                                rest: max(firstEntry.start, stop - passageRestMargin))
    }

    /// Whether a tap on the passage's own screen keeps its stop (spec 3.6): a sentence of its paragraph, played from
    /// `start`, reads to the paragraph's end again, before or after the stop. A sentence outside it ends the stop. So
    /// does a dark sentence inside it whose play starts at the next lit unit past the paragraph's end.
    static func tapKeepsPassage(_ passage: PassageParagraph, key: String, unit: String, start: Double) -> Bool {
        passage.key == key && passage.units.contains(unit) && start < passage.stop
    }
}
