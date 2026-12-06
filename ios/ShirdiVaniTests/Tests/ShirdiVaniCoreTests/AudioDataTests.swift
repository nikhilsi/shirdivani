import XCTest
@testable import ShirdiVaniCore

/// Spec 7, step 5: the voices catalog and every timing file decode with the app's models, and each chapter's
/// timings list its units in order with rising starts. Reads data/app; skips when the audio isn't built.
final class AudioDataTests: XCTestCase {

    private func dataDir() throws -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let dir = url.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("voices.json").path) else {
            throw XCTSkip("data/app has no voices.json. Run scripts/write_audio_catalog.py and scripts/build_app_data.py.")
        }
        return dir
    }

    /// Sai Anand is the default and Avani the backup (Dec 1). Between them every chapter plays: Sai Anand lacks
    /// only the chapters it leaves out (6, 8 and 20, incomplete), and Avani reads every one.
    func testTheDefaultAndBackupVoicesCoverEveryReading() throws {
        let dir = try dataDir()
        let catalog = try DataFile.decode(VoiceCatalog.self, at: dir.appendingPathComponent("voices.json"))
        let index = try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
        let keys = Set(index.chapters.map(\.key))
        XCTAssertEqual(catalog.defaultVoice, "saianand")
        XCTAssertEqual(catalog.backupVoice, "avani")
        let saianand = try XCTUnwrap(catalog.defaultVoiceEntry)
        let avani = try XCTUnwrap(catalog.backupVoiceEntry)
        XCTAssertEqual(saianand.name, "Sai Anand Foundation")
        XCTAssertEqual(avani.name, "Avani Pandya")
        XCTAssertEqual(Set(avani.readings.keys), keys)
        XCTAssertEqual(Set(saianand.leftOut?.keys ?? [:].keys), ["6", "8", "20"])
        XCTAssertEqual(Set(saianand.readings.keys), keys.subtracting(["6", "8", "20"]))
        for key in keys {
            XCTAssertNotNil(PlaybackLogic.voice(for: key, in: catalog.fallbackOrder(chosen: nil)), key)
        }
        // The picker's order starts with the default and the backup, and every voice says where it comes from,
        // and its whole download has every chapter (step 7).
        XCTAssertEqual(Array(catalog.voices.map(\.id).prefix(2)), ["saianand", "avani"])
        for voice in catalog.voices {
            XCTAssertFalse((voice.credit ?? "").isEmpty, voice.id)
            XCTAssertEqual(catalog.wholeBook(for: voice, order: index.chapters.map(\.key)).count, keys.count, voice.id)
        }
        for voice in catalog.voices {
            XCTAssertTrue(Set(voice.readings.keys).isDisjoint(with: Set(voice.leftOut?.keys ?? [:].keys)), voice.id)
            for (key, file) in voice.readings {
                XCTAssertEqual(file.file, "\(voice.id)/\(key).m4a")
                XCTAssertGreaterThan(file.bytes, 0)
                XCTAssertGreaterThan(file.seconds, 60)
                XCTAssertEqual(file.url(base: catalog.baseUrl)?.absoluteString, "https://audio.shirdivani.app/\(voice.id)/\(key).m4a")
            }
        }
    }

    func testEveryTimingFileListsItsChaptersUnitsInOrderWithRisingStarts() throws {
        let dir = try dataDir()
        let catalog = try DataFile.decode(VoiceCatalog.self, at: dir.appendingPathComponent("voices.json"))
        for voice in catalog.voices {
            for key in voice.readings.keys {
                let t = try DataFile.decode(ChapterTimings.self, at: dir.appendingPathComponent("timings/\(voice.id)/\(key).json"))
                let chapter = try DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(key).json"))
                XCTAssertEqual(t.chapter, key)
                XCTAssertEqual(t.entries.map(\.id), chapter.units.map(\.id), "\(voice.id) \(key)")
                for (a, b) in zip(t.entries, t.entries.dropFirst()) {
                    XCTAssertLessThanOrEqual(a.start, b.start, "\(voice.id) \(key) \(b.id)")
                }
            }
        }
    }

    /// Word times (#716): every bundled entry with word times is a lit sentence or note, has one start for each
    /// word after the first by the app's own count (ReaderLogic.wordRanges, the same split word_timings.py uses),
    /// and keeps each word lit at least 0.1 s, the last included. Most lit sentences have them in every voice.
    func testWordTimesMatchTheAppsCountOfEachSentencesWords() throws {
        let dir = try dataDir()
        let catalog = try DataFile.decode(VoiceCatalog.self, at: dir.appendingPathComponent("voices.json"))
        for voice in catalog.voices {
            var lit = 0, timed = 0
            for key in voice.readings.keys {
                let t = try DataFile.decode(ChapterTimings.self, at: dir.appendingPathComponent("timings/\(voice.id)/\(key).json"))
                let chapter = try DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(key).json"))
                let units = Dictionary(uniqueKeysWithValues: chapter.units.map { ($0.id, $0) })
                for e in t.entries {
                    let unit = try XCTUnwrap(units[e.id])
                    let drawn = e.passed && (unit.kind == .sentence || unit.kind == .note)
                    if drawn { lit += 1 }
                    guard let words = e.words else { continue }
                    timed += 1
                    XCTAssertTrue(drawn, "\(voice.id) \(e.id): word times on a unit that isn't a lit sentence")
                    XCTAssertEqual(ReaderLogic.wordRanges(in: unit.text).count, words.count + 1, "\(voice.id) \(e.id)")
                    let starts = [e.start] + words
                    for (a, b) in zip(starts, starts.dropFirst() + [e.end]) {
                        XCTAssertGreaterThanOrEqual(b - a, 0.1 - 1e-9, "\(voice.id) \(e.id)")
                    }
                }
            }
            XCTAssertGreaterThan(Double(timed), 0.95 * Double(lit), "\(voice.id): \(timed) of \(lit) lit sentences have word times")
        }
    }
}
