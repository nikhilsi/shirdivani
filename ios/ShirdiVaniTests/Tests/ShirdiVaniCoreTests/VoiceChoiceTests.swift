import XCTest
@testable import ShirdiVaniCore

/// Step 7: the voice picker's lines, a voice's whole download, and the launch clean-up (spec 3.3, 4.2).
final class VoiceChoiceTests: XCTestCase {

    private let order = ["1", "2", "6", "8", "16-17", "20", "E"]

    private func voice(_ keys: [String], id: String, name: String? = nil) -> Voice {
        Voice(id: id, name: name ?? id.capitalized,
              readings: Dictionary(uniqueKeysWithValues: keys.map { ($0, AudioFile(file: "\(id)/\($0).m4a", seconds: 600, bytes: 10)) }),
              leftOut: nil)
    }

    /// Sai Anand is the default and lacks 6, 8 and 20; Avani is the backup and reads them all; Surekha lacks 2 and
    /// 6, which play in the default where it has them and in the backup where it doesn't.
    private var catalog: VoiceCatalog {
        VoiceCatalog(baseUrl: "https://audio.shirdivani.app/", defaultVoice: "saianand", backupVoice: "avani",
                     voices: [voice(order.filter { !["6", "8", "20"].contains($0) }, id: "saianand", name: "Sai Anand Foundation"),
                              voice(order, id: "avani", name: "Avani Pandya"),
                              voice(order.filter { !["2", "6"].contains($0) }, id: "surekha", name: "Surekha Pandurangan")])
    }

    func testTheDefaultsMissingChaptersFillInFromTheBackup() throws {
        let saianand = try XCTUnwrap(catalog.voice("saianand"))
        let fill = catalog.fillIns(for: saianand, order: order)
        XCTAssertEqual(fill.map(\.voice.id), ["avani"])
        XCTAssertEqual(fill.first?.keys, ["6", "8", "20"])
    }

    func testAnotherVoicesMissingChaptersFillInFromTheDefaultThenTheBackup() throws {
        let surekha = try XCTUnwrap(catalog.voice("surekha"))
        let fill = catalog.fillIns(for: surekha, order: order)
        XCTAssertEqual(fill.map(\.voice.id), ["saianand", "avani"])
        XCTAssertEqual(fill.map(\.keys), [["2"], ["6"]])
    }

    func testTheBackupLacksNothing() throws {
        XCTAssertTrue(catalog.fillIns(for: try XCTUnwrap(catalog.voice("avani")), order: order).isEmpty)
    }

    func testAVoicesWholeBookHasEveryChapterInBookOrder() throws {
        let book = catalog.wholeBook(for: try XCTUnwrap(catalog.voice("saianand")), order: order)
        XCTAssertEqual(book.map(\.file), ["saianand/1.m4a", "saianand/2.m4a", "avani/6.m4a", "avani/8.m4a",
                                          "saianand/16-17.m4a", "avani/20.m4a", "saianand/E.m4a"])
    }

    func testAllFilesListsEveryVoicesReadings() {
        XCTAssertEqual(catalog.allFiles.count, 4 + 7 + 5)
        XCTAssertTrue(catalog.allFiles.contains("surekha/E.m4a"))
    }

    func testTheFillInLine() {
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["6", "8", "20"], voiceName: "Avani Pandya"),
                       "Chapters 6, 8 and 20 play in Avani Pandya's voice.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["37"], voiceName: "Sai Anand Foundation"),
                       "Chapter 37 plays in Sai Anand Foundation's voice.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["16-17"], voiceName: "Avani Pandya"),
                       "Chapters 16-17 play in Avani Pandya's voice.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["E"], voiceName: "Avani Pandya"),
                       "The Epilogue plays in Avani Pandya's voice.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["6", "E"], voiceName: "Avani Pandya"),
                       "Chapter 6 and the Epilogue play in Avani Pandya's voice.")
    }

    func testAVoiceWithoutACreditStillDecodes() throws {
        let dec = JSONDecoder(); dec.keyDecodingStrategy = .convertFromSnakeCase
        let c = try dec.decode(VoiceCatalog.self, from: Data(#"{"base_url":"b","default_voice":"a","voices":[{"id":"a","name":"A","readings":{},"credit":"From A's podcast."},{"id":"b","name":"B","readings":{}}]}"#.utf8))
        XCTAssertEqual(c.voice("a")?.credit, "From A's podcast.")
        XCTAssertNil(c.voice("b")?.credit)
    }

    /// The launch clean-up removes saved files the build no longer lists, and only those.
    func testUnlistedFilesAreOnlyThoseTheCatalogDoesntName() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("sv-audio-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        for f in ["avani/1.m4a", "avani/2.m4a", "old/1.m4a", "stray.txt"] {
            let url = root.appendingPathComponent(f)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data([1]).write(to: url)
        }
        let found = PlaybackLogic.unlistedFiles(in: root, listed: ["avani/1.m4a", "avani/2.m4a"])
        let base = root.resolvingSymlinksInPath().path + "/"
        XCTAssertEqual(Set(found.map { String($0.resolvingSymlinksInPath().path.dropFirst(base.count)) }), ["old/1.m4a", "stray.txt"])
        XCTAssertTrue(PlaybackLogic.unlistedFiles(in: root.appendingPathComponent("nowhere"), listed: []).isEmpty)
    }
}
