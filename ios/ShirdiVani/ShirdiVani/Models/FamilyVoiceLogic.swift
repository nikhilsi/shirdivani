import Foundation

/// Family voices (#694, docs/family-voice-spec.md): the index of a family's recordings and its rules, in plain Swift
/// with no files, audio or recognizer, so the test package can compile them. FamilyVoiceStore keeps the index on the
/// phone and calls these; it writes the index before the list in memory changes.
///
/// - One person is one voice, across all their chapters (F2). A name typed again in other capitals joins the voice
///   first given that name.
/// - The same person recording the same chapter again replaces the first recording (F2; the screen asks first).
/// - Voice and recording numbers are never reused: the index keeps the next of each, so a saved voice choice or place
///   can't come to point at someone else (AmritBani review, finding 5). A lost index is rebuilt from the recordings'
///   folders (recovered), with new voice numbers past every one used before.
/// - A recording is saved before its timing. Its timing state: saved, timing, then timed or failed (F3). One saved,
///   failed, or cut off by the app closing (timing, read back at launch) is timed again at the next launch.
/// - As voices, family voices come after the catalog's six, so the voice picker, the fallback, Continue and the
///   parayan read one list (F6). Their recordings are known by a "family:" path, which no server path can be.

/// Where a family recording's timing is (F3).
nonisolated enum FamilyTimingState: String, Codable, Sendable {
    /// Saved, waiting to be timed: just added, or its timing stopped because the sheet closed.
    case saved
    /// Being timed now. Read back from the index at launch, it means the app closed mid-timing.
    case timing
    /// Timed. `lit` and `total` say how many of the chapter's units light.
    case timed
    /// The timing failed (the recognizer or its model couldn't run). Tried again at the next launch.
    case failed
}

/// A family voice: one person, named as first given, with a number that's never reused.
nonisolated struct FamilyVoiceName: Codable, Equatable, Sendable {
    let number: Int
    let name: String
}

/// One family recording of one chapter.
nonisolated struct FamilyRecording: Codable, Equatable, Identifiable, Sendable {
    let number: Int
    /// The voice's number (FamilyVoiceName.number).
    let voice: Int
    /// The chapter's key: "11", "16-17", "E".
    let chapter: String
    /// Its path under the FamilyVoices folder: its own folder, named by its number, and a file named for sharing,
    /// "3/Mataji, Chapter XI.m4a" (AmritBani review, finding 12).
    let file: String
    var seconds: Double
    var bytes: Int
    var timing: FamilyTimingState
    /// Units lit and the chapter's units, once timed.
    var lit: Int
    var total: Int
    let added: Date

    var id: Int { number }
    /// Its folder under FamilyVoices, which holds the recording and, once timed, its timing.
    var folder: String { "\(number)" }
    /// Its timing, beside the recording.
    var timingFile: String { "\(number)/timing.json" }
    /// Plays with the highlight: timed, with at least one unit lit (AmritBani review, finding 9). Until then it plays
    /// without it.
    var isTimed: Bool { timing == .timed && lit > 0 }
}

/// The FamilyVoices folder's index.json.
nonisolated struct FamilyIndex: Codable, Equatable, Sendable {
    var nextVoice = 1
    var nextRecording = 1
    var voices: [FamilyVoiceName] = []
    var recordings: [FamilyRecording] = []
}

nonisolated enum FamilyVoiceLogic {

    // MARK: Names and numbers

    /// A family voice's ID in the voice list and the settings: "family-3". No catalog voice is named so.
    static func voiceID(_ number: Int) -> String { "family-\(number)" }

    static func isFamilyVoice(_ id: String) -> Bool { number(ofVoice: id) != nil }

    static func number(ofVoice id: String) -> Int? {
        guard id.hasPrefix("family-") else { return nil }
        return Int(id.dropFirst("family-".count))
    }

    /// A family recording's file as the player knows it: "family:3/Mataji, Chapter XI.m4a". A server path is
    /// "avani/11.m4a", so this can't be one: downloads skip it and it never streams.
    static let filePrefix = "family:"

    static func isFamilyFile(_ file: String) -> Bool { file.hasPrefix(filePrefix) }

    /// The path under the FamilyVoices folder of a family file, or nil for any other file.
    static func path(ofFile file: String) -> String? {
        isFamilyFile(file) ? String(file.dropFirst(filePrefix.count)) : nil
    }

    /// A name as typed, tidied: no spaces at the ends, and one space between words.
    static func cleanName(_ typed: String) -> String {
        typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The family voice with this name, in any capitals, so "mataji" joins Mataji (AmritBani review, finding 11).
    static func voice(named typed: String, in index: FamilyIndex) -> FamilyVoiceName? {
        let name = cleanName(typed)
        guard !name.isEmpty else { return nil }
        return index.voices.first { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
    }

    /// The recording this person already has of this chapter, which a new one replaces.
    static func recording(named typed: String, chapter: String, in index: FamilyIndex) -> FamilyRecording? {
        guard let voice = voice(named: typed, in: index) else { return nil }
        return index.recordings.first { $0.voice == voice.number && $0.chapter == chapter }
    }

    /// The recording's file name: "Mataji, Chapter XI.m4a", the name made safe for a file (no slashes or colons, no
    /// dot at its start) and kept short.
    static func fileName(name: String, chapterLine: String) -> String {
        var safe = String(cleanName(name).map { "/:\\".contains($0) ? "-" : $0 }.prefix(60))
        while safe.hasPrefix(".") { safe.removeFirst() }
        if safe.isEmpty { safe = "-" }
        return "\(safe), \(chapterLine).m4a"
    }

    // MARK: Adding and removing

    /// A new recording, saved before its timing: the person's voice (an existing one by name, else a new number) and
    /// the next recording number. Any recording this voice had of the chapter is replaced. Nil for an empty name.
    /// `taken` are recording numbers whose folders are already on the phone (a save cut off before its index was
    /// written), skipped so nothing there is ever overwritten.
    static func adding(_ index: FamilyIndex, name typed: String, chapter: String, chapterLine: String, seconds: Double,
                       bytes: Int, added: Date, taken: Set<Int> = [])
        -> (index: FamilyIndex, recording: FamilyRecording, replaced: [FamilyRecording])? {
        let name = cleanName(typed)
        guard !name.isEmpty else { return nil }
        var next = index
        let voice: FamilyVoiceName
        if let existing = Self.voice(named: name, in: index) {
            voice = existing
        } else {
            voice = FamilyVoiceName(number: index.nextVoice, name: name)
            next.voices.append(voice)
            next.nextVoice += 1
        }
        var number = index.nextRecording
        while taken.contains(number) { number += 1 }
        next.nextRecording = number + 1
        let recording = FamilyRecording(number: number, voice: voice.number, chapter: chapter,
                                        file: "\(number)/\(fileName(name: voice.name, chapterLine: chapterLine))",
                                        seconds: seconds, bytes: bytes, timing: .saved, lit: 0, total: 0, added: added)
        let replaced = index.recordings.filter { $0.voice == voice.number && $0.chapter == chapter }
        next.recordings = index.recordings.filter { !($0.voice == voice.number && $0.chapter == chapter) } + [recording]
        return (next, recording, replaced)
    }

    /// The index without this recording, and without its voice when that was the voice's last recording. The numbers
    /// to come don't change, so neither number is used again. Nil when there's no such recording.
    static func removing(_ index: FamilyIndex, recording number: Int) -> FamilyIndex? {
        guard let gone = index.recordings.first(where: { $0.number == number }) else { return nil }
        var next = index
        next.recordings.removeAll { $0.number == number }
        if !next.recordings.contains(where: { $0.voice == gone.voice }) {
            next.voices.removeAll { $0.number == gone.voice }
        }
        return next
    }

    /// Numbers that can't be used again however the index was lost: the next numbers are past every recording and
    /// every folder on the phone (`folders`, the numbered folders under FamilyVoices).
    static func settled(_ index: FamilyIndex, folders: Set<Int>) -> FamilyIndex {
        var next = index
        next.nextRecording = max(index.nextRecording, (index.recordings.map(\.number) + folders).max().map { $0 + 1 } ?? 1)
        next.nextVoice = max(index.nextVoice, (index.voices.map(\.number) + index.recordings.map(\.voice)).max().map { $0 + 1 } ?? 1)
        return next
    }

    // MARK: An index lost (family voices review, S2)

    /// What a numbered folder holds, read back when the index is lost or can't be decoded.
    struct Found: Equatable, Sendable {
        let number: Int
        /// The recording's file name, "Mataji, Chapter XI.m4a".
        let fileName: String
        /// From its timing.json, when it was timed: the chapter and how many units light.
        var timedChapter: String? = nil
        var lit: Int? = nil
        var total: Int? = nil
        let seconds: Double
        let bytes: Int
        let added: Date
    }

    /// The name and chapter a recording's file name gives: "Mataji, Chapter XI.m4a" is Mataji's chapter XI. The chapter
    /// is the chapter line the name ends with, so a name with a comma in it still reads back whole. `lines` are the
    /// book's chapter lines by key.
    static func nameAndChapter(fileName: String, lines: [String: String]) -> (name: String, chapter: String)? {
        guard fileName.hasSuffix(".m4a") else { return nil }
        let base = String(fileName.dropLast(".m4a".count))
        for (key, line) in lines.sorted(by: { $0.value.count > $1.value.count }) where base.hasSuffix(", " + line) {
            let name = cleanName(String(base.dropLast(line.count + 2)))
            if !name.isEmpty { return (name, key) }
        }
        return nil
    }

    /// The recordings found in numbered folders, added to `index` (the index read at launch, or an empty one) with the
    /// names their files give, so none is left unlisted. One person is one voice again by name; new voice numbers start
    /// at `index.nextVoice`, which the caller raises past every number used before (FamilyVoiceStore keeps it outside
    /// the index too), so a saved choice of an old number can't come to name someone else. One timed comes back
    /// timed; the rest are saved, to be timed at launch. A file whose name can't be read is left where it is.
    static func recovered(_ found: [Found], into index: FamilyIndex, lines: [String: String]) -> FamilyIndex {
        var next = index
        let listed = Set(index.recordings.map(\.number))
        for f in found.sorted(by: { $0.number < $1.number }) where !listed.contains(f.number) {
            guard let parsed = nameAndChapter(fileName: f.fileName, lines: lines) else { continue }
            let voice: FamilyVoiceName
            if let existing = Self.voice(named: parsed.name, in: next) {
                voice = existing
            } else {
                voice = FamilyVoiceName(number: next.nextVoice, name: parsed.name)
                next.voices.append(voice)
                next.nextVoice += 1
            }
            let timed = f.lit != nil && f.total != nil
            next.recordings.append(FamilyRecording(number: f.number, voice: voice.number, chapter: f.timedChapter ?? parsed.chapter,
                                                   file: "\(f.number)/\(f.fileName)", seconds: f.seconds, bytes: f.bytes,
                                                   timing: timed ? .timed : .saved, lit: f.lit ?? 0, total: f.total ?? 0,
                                                   added: f.added))
            next.nextRecording = max(next.nextRecording, f.number + 1)
        }
        next.recordings.sort { $0.number < $1.number }
        return next
    }

    // MARK: Timing (F3)

    /// Its timing starts: from saved or failed. Nil while it's already being timed, once it's timed, or when it's gone.
    static func startTiming(_ index: FamilyIndex, recording number: Int) -> FamilyIndex? {
        change(index, number, from: [.saved, .failed]) { $0.timing = .timing }
    }

    /// Its timing finished: timed, with how many units light. Nil when it isn't being timed (removed or replaced
    /// meanwhile).
    static func finishTiming(_ index: FamilyIndex, recording number: Int, lit: Int, total: Int) -> FamilyIndex? {
        change(index, number, from: [.timing]) {
            $0.timing = .timed
            $0.lit = lit
            $0.total = total
        }
    }

    /// Its timing failed. Nil when it isn't being timed.
    static func failTiming(_ index: FamilyIndex, recording number: Int) -> FamilyIndex? {
        change(index, number, from: [.timing]) { $0.timing = .failed }
    }

    /// Its timing stopped (the sheet closed): saved again, to be timed at the next launch. Nil when it isn't being
    /// timed.
    static func stopTiming(_ index: FamilyIndex, recording number: Int) -> FamilyIndex? {
        change(index, number, from: [.timing]) { $0.timing = .saved }
    }

    /// The index as read at launch: a recording left in timing was cut off by the app closing, so it's saved again.
    static func atLaunch(_ index: FamilyIndex) -> FamilyIndex {
        var next = index
        for i in next.recordings.indices where next.recordings[i].timing == .timing {
            next.recordings[i].timing = .saved
        }
        return next
    }

    /// What the launch times again, oldest first: every recording saved or failed.
    static func toTime(_ index: FamilyIndex) -> [FamilyRecording] {
        index.recordings.filter { $0.timing == .saved || $0.timing == .failed }.sorted { $0.number < $1.number }
    }

    private static func change(_ index: FamilyIndex, _ number: Int, from states: Set<FamilyTimingState>,
                               _ apply: (inout FamilyRecording) -> Void) -> FamilyIndex? {
        guard let i = index.recordings.firstIndex(where: { $0.number == number }),
              states.contains(index.recordings[i].timing) else { return nil }
        var next = index
        apply(&next.recordings[i])
        return next
    }

    /// The summary's numbers from a chapter's timing: the units lit, of all its units (the title, the summary, the
    /// headings, the sentences, the notes and the closing line, which a reader reads aloud and which light).
    static func summary(_ entries: [TimingEntry]) -> (lit: Int, total: Int) {
        (entries.filter(\.passed).count, entries.count)
    }

    /// Fewer than half lit: the screen says the others won't be highlighted but the whole recording plays (AmritBani's
    /// rule).
    static func isFew(lit: Int, total: Int) -> Bool { lit * 2 < total }

    // MARK: As voices (F6)

    /// Each family voice with a recording, in the order added, as a voice the player reads: its chapters from the
    /// phone, by their "family:" files. A voice whose last recording was removed is gone from the list.
    static func voices(_ index: FamilyIndex) -> [Voice] {
        index.voices.compactMap { v in
            let recordings = index.recordings.filter { $0.voice == v.number }
            guard !recordings.isEmpty else { return nil }
            let readings = Dictionary(recordings.map { r in
                (r.chapter, AudioFile(file: filePrefix + r.file, seconds: r.seconds, bytes: r.bytes))
            }, uniquingKeysWith: { _, later in later })
            return Voice(id: voiceID(v.number), name: v.name, readings: readings, leftOut: nil)
        }
    }

    /// Every recording, by voice in the order added, then by chapter in book order: Settings' Family voices.
    static func rows(_ index: FamilyIndex, order: [String]) -> [FamilyRecording] {
        let place = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        return index.recordings.sorted {
            ($0.voice, place[$0.chapter] ?? Int.max, $0.number) < ($1.voice, place[$1.chapter] ?? Int.max, $1.number)
        }
    }
}

nonisolated extension VoiceCatalog {
    /// The catalog with the family voices after its own six (F6). The default and the backup stay the catalog's, so a
    /// family voice never plays a chapter it wasn't chosen for.
    func adding(_ family: [Voice]) -> VoiceCatalog {
        VoiceCatalog(baseUrl: baseUrl, defaultVoice: defaultVoice, backupVoice: backupVoice, voices: voices + family)
    }
}
