import Foundation

/// The player's rules in plain Swift, with no AVFoundation, so the test package can compile them (spec 3.3,
/// 3.4, 5, 7). PlaybackService calls these. Adapted from AmritBani's PlaybackLogic: a chapter's entries take the
/// place of a bani's, and the playlist is the book from the chapter chosen to the end.
nonisolated enum PlaybackLogic {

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

    /// The unit playing at `time`, lit or not: what the Continue place records.
    static func playingUnit(at time: Double, in entries: [TimingEntry]) -> String? {
        entryIndex(at: time, in: entries).map { entries[$0].id }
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

    /// The chapters that play from `key` on: that one and every one after it in book order, that the voice
    /// reads. A chapter plays into the next to the end of the book.
    static func playlist(from key: String, order: [String], voice: Voice) -> [String] {
        guard let i = order.firstIndex(of: key) else { return [] }
        return order[i...].filter { voice.readings[$0] != nil }
    }

    // MARK: Places (spec 3.4)

    /// Where a saved place picks up in a chapter: its seconds when the player saved it, else its unit's start
    /// (a place saved by reading without audio), else the top.
    static func resumeTime(place: ContinuePlace, entries: [TimingEntry]) -> Double {
        if let seconds = place.seconds, seconds >= 0 { return seconds }
        return startTime(fromUnit: place.unit, in: entries) ?? 0
    }

    /// The place to save while playing: the chapter, the unit playing (or the chapter's first unit before the
    /// first entry starts) and the seconds.
    static func place(chapter: String, time: Double, entries: [TimingEntry], firstUnit: String?) -> ContinuePlace? {
        guard let unit = playingUnit(at: time, in: entries) ?? entries.first?.id ?? firstUnit else { return nil }
        return ContinuePlace(chapter: chapter, unit: unit, seconds: max(0, time))
    }
}
