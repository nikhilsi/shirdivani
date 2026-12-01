import Foundation

/// The voices and their timings, as scripts/build_app_data.py writes them to data/app (spec 4.2, 4.3; step 5).
/// The test package compiles this same file.

/// data/app/voices.json: every voice's readings on audio.shirdivani.app (spec 3.3, 4.2). Sai Anand Foundation's
/// reading is the default and Avani Pandya's the backup (Nikhil, Dec 1); the voice picker arrives in step 7 (#683).
nonisolated struct VoiceCatalog: Decodable {
    let baseUrl: String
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
}

nonisolated struct Voice: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    /// By chapter key: "11", "16-17", "E". Only readings that play: an incomplete one is in leftOut instead.
    let readings: [String: AudioFile]
    /// Chapters this voice doesn't play, with why (cut short, stops early, below the timing bar). Optional.
    let leftOut: [String: String]?
}

/// One reading's recording on the server: its path under the base address, its length and its size. The size
/// tells a whole download from a cut one.
nonisolated struct AudioFile: Decodable, Hashable {
    let file: String
    let seconds: Double
    let bytes: Int

    func url(base: String) -> URL? { URL(string: base + file) }
}

/// data/app/timings/<voice>/<key>.json: one entry per unit, in the chapter's order. A unit whose timing failed
/// its check (spec 4.3) has passed false: it stays dark, and its start is shared out between its lit neighbors.
nonisolated struct ChapterTimings: Decodable {
    let chapter: String
    let entries: [TimingEntry]
}

nonisolated struct TimingEntry: Decodable, Hashable {
    let id: String
    let start: Double
    let end: Double
    let passed: Bool
}
