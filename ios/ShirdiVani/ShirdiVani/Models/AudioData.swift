import Foundation

/// The voices and their timings, as scripts/build_app_data.py writes them to data/app (spec 4.2, 4.3; step 5).
/// The test package compiles this same file.

/// data/app/voices.json: every voice's readings on audio.shirdivani.app (spec 3.3, 4.2), in the order the voice
/// picker shows them. Sai Anand Foundation's reading is the default and Avani Pandya's the backup (Nikhil, Dec 1).
nonisolated struct VoiceCatalog: Decodable {
    /// A var only for the "-SVBaseURL" test aid (DataService).
    var baseUrl: String
    let defaultVoice: String
    /// The voice for a chapter the default lacks. Optional, so a catalog written before it existed still decodes.
    let backupVoice: String?
    let voices: [Voice]

    func voice(_ id: String) -> Voice? { voices.first { $0.id == id } }
    var defaultVoiceEntry: Voice? { voice(defaultVoice) ?? voices.first }
    var backupVoiceEntry: Voice? { backupVoice.flatMap(voice) }

    /// Where a chapter looks for a recording, in order: the chosen voice, the default, the backup (spec 3.3).
    func fallbackOrder(chosen: Voice?) -> [Voice] {
        var order: [Voice] = []
        for v in [chosen, defaultVoiceEntry, backupVoiceEntry].compactMap({ $0 }) where !order.contains(where: { $0.id == v.id }) {
            order.append(v)
        }
        return order
    }

    /// The chapters `voice` doesn't read, in book order, grouped by the voice that plays each one instead (the
    /// default, else the backup; spec 3.3). A chapter no voice reads isn't listed. For the voice picker's line,
    /// for example "Chapters VI, VIII and XX play in Avani Pandya's reading."
    func fillIns(for voice: Voice, order: [String]) -> [(voice: Voice, keys: [String])] {
        let fallback = fallbackOrder(chosen: voice)
        var groups: [(voice: Voice, keys: [String])] = []
        for key in order where voice.readings[key] == nil {
            guard let other = fallback.first(where: { $0.readings[key] != nil }) else { continue }
            if let i = groups.firstIndex(where: { $0.voice.id == other.id }) {
                groups[i].keys.append(key)
            } else {
                groups.append((other, [key]))
            }
        }
        return groups
    }

    /// The recordings a voice's whole book plays, in book order: its own and, for a chapter it lacks, the one that
    /// plays instead. What Settings, Downloads keeps for that voice, so every chapter plays without the internet.
    func wholeBook(for voice: Voice, order: [String]) -> [AudioFile] {
        let fallback = fallbackOrder(chosen: voice)
        return order.compactMap { key in fallback.lazy.compactMap { $0.readings[key] }.first }
    }

    /// Every file the catalog lists: what the launch clean-up keeps on the phone.
    var allFiles: Set<String> { Set(voices.flatMap { $0.readings.values.map(\.file) }) }
}

/// A voice as the picker shows it: its name, where the recording comes from, and which chapters play in another
/// voice. Equatable, so the player's Voice menu is rebuilt only when these change (AmritBani phone test round 1).
nonisolated struct VoiceChoice: Identifiable, Equatable {
    let id: String
    let name: String
    let credit: String
    /// One line per voice that fills in, for example "Chapters VI, VIII and XX play in Avani Pandya's reading."
    let fillIns: [String]
}

nonisolated struct Voice: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    /// By chapter key: "11", "16-17", "E". Only readings that play: an incomplete one is in leftOut instead.
    let readings: [String: AudioFile]
    /// Chapters this voice doesn't play, with why (cut short, stops early, below the timing bar). Optional.
    let leftOut: [String: String]?
    /// Where the recording comes from, for the voice picker. Optional, so an older catalog still decodes.
    var credit: String? = nil
    /// The voice in a sentence: "Avani Pandya's reading", "the Sai Anand Foundation's reading" (a foundation or a
    /// podcast has no voice; voices review, finding 8). Optional, so an older catalog still decodes.
    var reading: String? = nil

    var readingName: String { reading ?? String(localized: "\(name)'s reading") }
}

/// One reading's recording on the server: its path under the base address, its length, its size and its sha1. The
/// size tells a whole download from a cut one. A download is kept only when its sha1 matches too, so a phone never
/// keeps a copy that differs from the catalog's at the same size (voices review, finding 5). Optional, so an older
/// catalog still decodes.
nonisolated struct AudioFile: Decodable, Hashable {
    let file: String
    let seconds: Double
    let bytes: Int
    var sha1: String? = nil

    func url(base: String) -> URL? { URL(string: base + file) }
}

/// Voices share files: a voice's whole book includes the recordings that play for the chapters it lacks (the Sai
/// Anand Foundation's book has Avani Pandya's VI, VIII and XX). So Settings, Downloads stops and removes by voice,
/// not every file in the row (voices review, finding 1). A request is a voice whose whole book was asked for and
/// still has files downloading, with that book's files.
nonisolated enum SharedDownloads {
    /// What Stop cancels: the files the voice asked for, less those another voice's request still needs.
    static func toStop(_ voice: String, requests: [String: Set<String>]) -> Set<String> {
        let others = requests.filter { $0.key != voice }.values.reduce(into: Set<String>()) { $0.formUnion($1) }
        return (requests[voice] ?? []).subtracting(others)
    }

    /// What Remove deletes: the files of the voice's book on the phone, less those another voice's book needs while
    /// that book is wholly on the phone or still downloading. `books` is every voice's whole book.
    static func toRemove(_ voice: String, books: [String: Set<String>], stored: Set<String>, downloading: Set<String>) -> Set<String> {
        guard let book = books[voice] else { return [] }
        var keep = Set<String>()
        for (other, files) in books where other != voice && (downloading.contains(other) || files.isSubset(of: stored)) {
            keep.formUnion(files)
        }
        return book.intersection(stored).subtracting(keep)
    }
}

/// What a voice's row shows while its whole book downloads: the bytes of its files on the phone, and the bytes
/// received so far for its files still downloading. The background session fetches the book's files all at once,
/// so few finish until near the end; counting only finished files held the line at 59 MB for a long time on
/// Nikhil's iPhone (phone test T13).
nonisolated enum DownloadProgress {
    /// `book`: the voice's whole book. `stored`: its files whole on the phone. `tasks`: each background task still
    /// running, by task id, with its file; a task that finished, failed or was stopped isn't in it. `received`:
    /// bytes received so far, by task id. `shown`: what the row showed last in this download.
    ///
    /// Each file counts once: from the phone when it's there, else the most any running task for it has received,
    /// up to its size; a file two voices' books share counts once in each of their rows. The result is never less
    /// than `shown` (up to the book's size), so the line doesn't go back when a file fails its check, and never
    /// more than the book.
    static func bytes(book: [AudioFile], stored: Set<String>, tasks: [Int: String], received: [Int: Int], shown: Int) -> Int {
        var onTheWay: [String: Int] = [:]
        for (id, file) in tasks {
            onTheWay[file] = max(onTheWay[file] ?? 0, received[id] ?? 0)
        }
        var seen = Set<String>()
        var total = 0
        var count = 0
        for f in book where seen.insert(f.file).inserted {
            total += f.bytes
            count += stored.contains(f.file) ? f.bytes : min(f.bytes, onTheWay[f.file] ?? 0)
        }
        return min(total, max(shown, count))
    }

    /// Bytes received so far, by task id, with a new `report` taken in: the session's latest counts, or a listing's
    /// at launch. Only tasks in `running` are kept, so a stopped task's late report doesn't come back, and a task's
    /// count never goes down, since a listing can be older than the last report.
    static func merge(_ received: [Int: Int], _ report: [Int: Int], running: Set<Int>) -> [Int: Int] {
        var next = received.filter { running.contains($0.key) }
        for (task, bytes) in report where running.contains(task) {
            next[task] = max(next[task] ?? 0, bytes)
        }
        return next
    }
}

/// data/app/timings/<voice>/<key>.json: one entry per unit, in the chapter's order. A unit whose timing failed
/// its check (spec 4.3) has passed false: it stays dark, and its start is shared out between its lit neighbors.
/// Encodable too: a family voice's timing is worked out on the phone and kept beside its recording in the same form
/// (#694, FamilyVoiceStore).
nonisolated struct ChapterTimings: Codable {
    let chapter: String
    let entries: [TimingEntry]
}

nonisolated struct TimingEntry: Codable, Hashable {
    let id: String
    let start: Double
    let end: Double
    let passed: Bool
    /// On a lit sentence or note: the start of each word after the first (word 1 starts with the unit), for the
    /// word being read (#716, scripts/word_timings.py). Nil: the sentence lights whole. Words are counted the
    /// way ReaderLogic.wordRanges splits the text.
    var words: [Double]? = nil
}
