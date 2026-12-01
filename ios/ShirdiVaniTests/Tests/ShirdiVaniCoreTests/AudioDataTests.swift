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
}
