import Foundation

/// The player's rules in plain Swift, with no AVFoundation, so the test package can compile them (spec 3.3,
/// 3.4, 5, 7). PlaybackService calls these. Adapted from AmritBani's PlaybackLogic: a chapter's entries take the
/// place of a bani's, and the playlist is the book from the chapter chosen to the end.
nonisolated enum PlaybackLogic {

    /// The saved files under `root` that `listed` doesn't name: what the launch clean-up removes. Links are
    /// resolved on both sides (on the phone /var is /private/var), so a mismatch can only keep a file, never remove
    /// a listed one. Not symlinks or folders, only regular files. AmritBani's, unchanged.
    static func unlistedFiles(in root: URL, listed: Set<String>) -> [URL] {
        let base = root.resolvingSymlinksInPath().path + "/"
        guard let items = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        var found: [URL] = []
        for case let url as URL in items {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            let path = url.resolvingSymlinksInPath().path
            guard path.hasPrefix(base), !listed.contains(String(path.dropFirst(base.count))) else { continue }
            found.append(url)
        }
        return found
    }

    /// Folders under `root` left empty, deepest first, so removing them in order empties their parents too: the
    /// launch clean-up removes them after the files (voices review, finding 10). Not `root` itself.
    static func emptyFolders(in root: URL) -> [URL] {
        guard let items = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else { return [] }
        var folders: [URL] = []
        for case let url as URL in items where (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            folders.append(url)
        }
        folders.sort { $0.pathComponents.count > $1.pathComponents.count }
        var removed = Set<String>()
        var empty: [URL] = []
        for folder in folders {
            let left = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? ["?"])
                .filter { !removed.contains(folder.appendingPathComponent($0).standardizedFileURL.path) }
            if left.isEmpty {
                empty.append(folder)
                removed.insert(folder.standardizedFileURL.path)
            }
        }
        return empty
    }

    /// The speeds offered (spec 3.3), as in AmritBani.
    static let speeds: [Float] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2]

    /// A saved speed, or 1 when it isn't one of the speeds offered.
    static func speed(saved: Float) -> Float { speeds.contains(saved) ? saved : 1 }

    // MARK: The unit being read

    /// The entry playing at `time`: the last one starting at or before it. Entries run back to back, so a short
    /// pause between sentences keeps the one before lit. Nil before the first entry starts.
    static func entryIndex(at time: Double, in entries: [TimingEntry]) -> Int? {
        var low = 0, high = entries.count - 1, found: Int?
        while low <= high {
            let mid = (low + high) / 2
            if entries[mid].start <= time {
                found = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return found
    }

    /// The unit to highlight at `time`, or nil before the first one, on a unit whose timing failed its check
    /// (spec 4.3), and past a unit's end. Most units end where the next starts, but a lit unit followed by words
    /// the text doesn't have (a reader's own prayer or aarti) ends at its last word, so nothing lights during
    /// those (timings review, finding 2).
    static func litUnit(at time: Double, in entries: [TimingEntry]) -> String? {
        guard let i = entryIndex(at: time, in: entries), entries[i].passed, time < entries[i].end else { return nil }
        return entries[i].id
    }

    /// The word being read inside the lit unit (#716): which word, of how many. The reader lights it only when
    /// the count matches its own count of the unit's words (ReaderLogic.wordRanges), so stale or mismatched
    /// timing data lights nothing word by word (AmritBani word highlight review, finding 1).
    struct LitWord: Equatable {
        let unit: String
        let index: Int
        let count: Int
    }

    /// The word being read at `time`: in the lit unit (litUnit's rules), when it has word times. Word 1 runs from
    /// the unit's start to word 2's; the last word to the unit's end. Nil when nothing is lit or the unit lights
    /// whole.
    static func litWord(at time: Double, in entries: [TimingEntry]) -> LitWord? {
        guard let i = entryIndex(at: time, in: entries), entries[i].passed, time < entries[i].end,
              let words = entries[i].words, !words.isEmpty else { return nil }
        // How many word starts after the first are at or before `time`: a binary search, as entries are.
        var low = 0, high = words.count
        while low < high {
            let mid = (low + high) / 2
            if words[mid] <= time { low = mid + 1 } else { high = mid }
        }
        return LitWord(unit: entries[i].id, index: low, count: words.count + 1)
    }

    /// The unit playing at `time`, lit or not: what the Continue place records.
    static func playingUnit(at time: Double, in entries: [TimingEntry]) -> String? {
        entryIndex(at: time, in: entries).map { entries[$0].id }
    }

    /// What the player tells the reader at `time` (NowReading): the unit lit, the unit playing and the word.
    struct ReadingNow: Equatable {
        var unit: String?
        var playing: String?
        var word: LitWord?
    }

    /// The unit lit, the unit playing and the word at `time`; nothing at all once the play has finished, until it
    /// plays again. The end of a play puts the clock back to 0, where a recording whose first unit starts at 0.0
    /// (ten of Nergish's chapters) would light its title again (#716 and #717 review, aside).
    static func readingNow(at time: Double, in entries: [TimingEntry], finished: Bool) -> ReadingNow {
        guard !finished else { return ReadingNow() }
        return ReadingNow(unit: litUnit(at: time, in: entries), playing: playingUnit(at: time, in: entries),
                          word: litWord(at: time, in: entries))
    }

    /// Where to start for a unit (tap to play, opening at a place): its own start when it's lit, else the next lit
    /// unit's, else its own estimated start. Nil when the unit isn't in the chapter.
    static func startTime(fromUnit id: String, in entries: [TimingEntry]) -> Double? {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return nil }
        return entries[i...].first(where: \.passed)?.start ?? entries[i].start
    }

    // MARK: Previous and next sentence (spec 3.3)

    /// Where Next goes: the start of the next lit unit after the one playing. Nil at the chapter's last.
    static func nextStart(after time: Double, in entries: [TimingEntry]) -> Double? {
        let current = entryIndex(at: time, in: entries) ?? -1
        return entries.indices.first { $0 > current && entries[$0].passed && entries[$0].start > time }.map { entries[$0].start }
    }

    /// Where Previous goes: the start of the unit playing when more than `grace` seconds of it have gone by (as a
    /// music player restarts a song), else the lit unit before it. Nil before the first one.
    static func previousStart(before time: Double, in entries: [TimingEntry], grace: Double = 2) -> Double? {
        guard let current = entryIndex(at: time, in: entries) else { return nil }
        if entries[current].passed, time - entries[current].start > grace { return entries[current].start }
        return entries.indices.last { $0 < current && entries[$0].passed }.map { entries[$0].start }
    }

    // MARK: The book as a playlist (spec 3.3)

    /// One chapter in a playlist and the voice it plays in.
    struct PlaylistEntry: Equatable {
        let key: String
        let voice: Voice
    }

    /// The voice a chapter plays in: the first in `voices` (the chosen voice, the default, the backup; see
    /// VoiceCatalog.fallbackOrder) that reads it. A chapter cut short or below the timing bar is left out of that
    /// voice's readings, so it falls through to the next voice (spec 3.3).
    static func voice(for key: String, in voices: [Voice]) -> Voice? {
        voices.first { $0.readings[key] != nil }
    }

    /// The chapters that play from `key` on: that one and every one after it in book order, each in its voice
    /// from `voices`. A chapter no voice reads is skipped. A chapter plays into the next to the end of the book.
    static func playlist(from key: String, order: [String], voices: [Voice]) -> [PlaylistEntry] {
        guard let i = order.firstIndex(of: key) else { return [] }
        return order[i...].compactMap { k in voice(for: k, in: voices).map { PlaylistEntry(key: k, voice: $0) } }
    }

    /// The voice picker's line for the chapters a voice lacks and the reading that plays them instead: "Chapter VI
    /// plays in Avani Pandya's reading.", "Chapters VI, VIII and XX play in ...", "The Epilogue plays in ...". Keys
    /// as the index has them ("16-17", "E"), numbered as the chapter lines number them, as the player bar does
    /// (voices review, finding 8); no comma before "and", as in the app's other lists.
    static func fillInLine(keys: [String], reading: String) -> String {
        let chapters = keys.filter { $0 != "E" }
        var items = chapters.map(numeral)
        if keys.contains("E") { items.append(chapters.isEmpty ? String(localized: "The Epilogue") : String(localized: "the Epilogue")) }
        let list = items.count < 2 ? items.joined() : items.dropLast().joined(separator: ", ") + String(localized: " and ") + items[items.count - 1]
        let pluralChapters = chapters.count > 1 || chapters.first?.contains("-") == true
        let subject = chapters.isEmpty ? list : (pluralChapters ? String(localized: "Chapters \(list)") : String(localized: "Chapter \(list)"))
        return items.count > 1 || pluralChapters
            ? String(localized: "\(subject) play in \(reading).")
            : String(localized: "\(subject) plays in \(reading).")
    }

    /// A chapter key as the chapter lines number it: "6" is "VI", "16-17" is "XVI & XVII".
    static func numeral(_ key: String) -> String {
        key.split(separator: "-").map { Int($0).map(roman) ?? String($0) }.joined(separator: " & ")
    }

    static func roman(_ number: Int) -> String {
        var n = number, out = ""
        for (value, letters) in [(100, "C"), (90, "XC"), (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
            while n >= value { out += letters; n -= value }
        }
        return out
    }

    /// Whether any voice in `voices` reads the chapter.
    static func canPlay(_ key: String, voices: [Voice]) -> Bool {
        voice(for: key, in: voices) != nil
    }

    // MARK: Places (spec 3.4)

    /// Which place a play writes to. Continue for daily reading; a parayan's own place for a parayan day; none
    /// for a random passage, which moves neither (spec 3.4, 3.6; player review finding 4).
    enum PlaceTarget: Equatable {
        case continueReading
        case parayan(String)
        case nowhere
    }

    /// The places a play or the reader can write: Continue and each running parayan's own (spec 3.4). AppSettings
    /// keeps them; this says which one a write moves, so a test can check the others stay put.
    struct Places: Equatable {
        var continuePlace: ContinuePlace?
        var parayanPlaces: [String: ContinuePlace]

        func place(for target: PlaceTarget) -> ContinuePlace? {
            switch target {
            case .continueReading: continuePlace
            case .parayan(let id): parayanPlaces[id]
            case .nowhere: nil
            }
        }

        /// A family recording replaced or removed (#694): every place in that voice and chapter keeps its unit and
        /// loses its seconds, which were a moment in the old recording, so it picks up by unit (resumeTime). Kept, a
        /// shorter new recording was sought past its end and the next chapter played (family voices review, S1).
        mutating func forgetSeconds(voice: String, chapter: String) {
            func forget(_ place: ContinuePlace?) -> ContinuePlace? {
                guard let place, place.voice == voice, place.chapter == chapter else { return place }
                return ContinuePlace(chapter: place.chapter, unit: place.unit, seconds: nil, voice: place.voice)
            }
            continuePlace = forget(continuePlace)
            parayanPlaces = parayanPlaces.mapValues { forget($0) ?? $0 }
        }

        /// Only the target's place moves. A random passage (nowhere) moves none (spec 3.6).
        mutating func set(_ place: ContinuePlace?, for target: PlaceTarget) {
            switch target {
            case .continueReading: continuePlace = place
            case .parayan(let id): parayanPlaces[id] = place
            case .nowhere: break
            }
        }
    }

    /// What can make the player write its place.
    enum PlaceEvent {
        case tick, pause, interruption, headphonesOut, streamFailed, background, chapterEnded, load, jump
    }

    /// The player writes its place only while it is playing, including the moment it stops (a pause from
    /// playing, an interruption that paused it, a failure mid-play). A paused player writes nothing: the reader
    /// may have moved Continue since, and a later lock or call must not put the paused chapter back (player
    /// review finding 1).
    static func writesPlace(on event: PlaceEvent, isPlaying: Bool) -> Bool {
        isPlaying
    }

    /// Where a saved place picks up in a chapter. Its seconds, when the player saved it in this same voice; else
    /// its unit's start in this voice's timings (a place saved by reading, in another voice, or with no voice);
    /// else the top. A place saved before places carried a voice could be in either voice (Avani Pandya was the
    /// first default), so the unit decides.
    static func resumeTime(place: ContinuePlace, entries: [TimingEntry], voice: String) -> Double {
        if let seconds = place.seconds, seconds >= 0, place.voice == voice { return seconds }
        return startTime(fromUnit: place.unit, in: entries) ?? 0
    }

    /// The place to save while playing: the chapter, the unit playing (or the chapter's first unit before the
    /// first entry starts), the seconds and the voice.
    static func place(chapter: String, time: Double, entries: [TimingEntry], firstUnit: String?, voice: String) -> ContinuePlace? {
        guard let unit = playingUnit(at: time, in: entries) ?? entries.first?.id ?? firstUnit else { return nil }
        return ContinuePlace(chapter: chapter, unit: unit, seconds: max(0, time), voice: voice)
    }
}
