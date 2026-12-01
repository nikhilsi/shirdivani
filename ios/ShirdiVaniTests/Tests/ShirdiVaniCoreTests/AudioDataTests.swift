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

    func testTheCatalogHasTheDefaultVoiceWithEveryReading() throws {
        let dir = try dataDir()
        let catalog = try DataFile.decode(VoiceCatalog.self, at: dir.appendingPathComponent("voices.json"))
        let index = try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
        XCTAssertEqual(catalog.defaultVoice, "avani")
        let avani = try XCTUnwrap(catalog.defaultVoiceEntry)
        XCTAssertEqual(avani.name, "Avani Pandya")
        XCTAssertEqual(Set(avani.readings.keys), Set(index.chapters.map(\.key)))
        for (key, file) in avani.readings {
            XCTAssertEqual(file.file, "avani/\(key).m4a")
            XCTAssertGreaterThan(file.bytes, 0)
            XCTAssertGreaterThan(file.seconds, 60)
            XCTAssertEqual(file.url(base: catalog.baseUrl)?.absoluteString, "https://audio.shirdivani.app/avani/\(key).m4a")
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
