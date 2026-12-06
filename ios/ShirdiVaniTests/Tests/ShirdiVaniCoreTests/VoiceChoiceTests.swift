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

    /// Numbered as the chapter lines and the player bar number them, and naming the reading, not a voice: a
    /// foundation has none (voices review, finding 8).
    func testTheFillInLine() {
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["6", "8", "20"], reading: "Avani Pandya's reading"),
                       "Chapters VI, VIII and XX play in Avani Pandya's reading.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["37"], reading: "the Sai Anand Foundation's reading"),
                       "Chapter XXXVII plays in the Sai Anand Foundation's reading.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["16-17"], reading: "Avani Pandya's reading"),
                       "Chapters XVI & XVII play in Avani Pandya's reading.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["E"], reading: "Avani Pandya's reading"),
                       "The Epilogue plays in Avani Pandya's reading.")
        XCTAssertEqual(PlaybackLogic.fillInLine(keys: ["6", "E"], reading: "Avani Pandya's reading"),
                       "Chapter VI and the Epilogue play in Avani Pandya's reading.")
    }

    func testChapterNumeralsMatchTheChapterLines() {
        XCTAssertEqual(["1", "4", "9", "14", "40", "44", "49", "50"].map(PlaybackLogic.numeral),
                       ["I", "IV", "IX", "XIV", "XL", "XLIV", "XLIX", "L"])
        XCTAssertEqual(PlaybackLogic.numeral("43-44"), "XLIII & XLIV")
    }

    func testAVoiceWithoutAReadingPhraseUsesItsName() throws {
        let dec = JSONDecoder(); dec.keyDecodingStrategy = .convertFromSnakeCase
        let c = try dec.decode(VoiceCatalog.self, from: Data(#"{"base_url":"b","default_voice":"a","voices":[{"id":"a","name":"Sai Anand Foundation","readings":{"1":{"file":"a/1.m4a","seconds":1,"bytes":2,"sha1":"ab"}},"reading":"the Sai Anand Foundation's reading"},{"id":"b","name":"Avani Pandya","readings":{"1":{"file":"b/1.m4a","seconds":1,"bytes":2}}}]}"#.utf8))
        XCTAssertEqual(c.voice("a")?.readingName, "the Sai Anand Foundation's reading")
        XCTAssertEqual(c.voice("b")?.readingName, "Avani Pandya's reading")
        XCTAssertEqual(c.voice("a")?.readings["1"]?.sha1, "ab")
        XCTAssertNil(c.voice("b")?.readings["1"]?.sha1)
    }

    // MARK: Voices that share files (voices review, finding 1)

    /// Sai Anand's book has Avani's 6, 8 and 20.
    private let books: [String: Set<String>] = [
        "saianand": ["saianand/1.m4a", "avani/6.m4a", "avani/8.m4a"],
        "avani": ["avani/1.m4a", "avani/6.m4a", "avani/8.m4a"],
        "surekha": ["surekha/1.m4a", "surekha/6.m4a", "surekha/8.m4a"],
    ]

    func testStoppingOneVoiceLeavesTheFilesAnotherVoiceStillWants() {
        let both = ["saianand": books["saianand"]!, "avani": books["avani"]!]
        XCTAssertEqual(SharedDownloads.toStop("avani", requests: both), ["avani/1.m4a"])
        XCTAssertEqual(SharedDownloads.toStop("saianand", requests: both), ["saianand/1.m4a"])
        XCTAssertEqual(SharedDownloads.toStop("avani", requests: ["avani": books["avani"]!]), books["avani"])
        XCTAssertEqual(SharedDownloads.toStop("surekha", requests: both), [])
    }

    func testRemovingAvaniKeepsTheFilesSaiAnandsWholeBookNeeds() {
        let all = books["saianand"]!.union(books["avani"]!)
        XCTAssertEqual(SharedDownloads.toRemove("avani", books: books, stored: all, downloading: []), ["avani/1.m4a"])
        XCTAssertEqual(SharedDownloads.toRemove("saianand", books: books, stored: all, downloading: []), ["saianand/1.m4a"])
    }

    func testRemovingAvaniWithSaiAnandOnlyPartlyOnThePhoneDeletesTheSharedFiles() {
        let stored = books["avani"]!          // Sai Anand's own chapter isn't on the phone
        XCTAssertEqual(SharedDownloads.toRemove("avani", books: books, stored: stored, downloading: []), books["avani"])
    }

    func testRemovingAvaniWhileSaiAnandDownloadsKeepsWhatSaiAnandNeeds() {
        let stored = books["avani"]!
        XCTAssertEqual(SharedDownloads.toRemove("avani", books: books, stored: stored, downloading: ["saianand"]), ["avani/1.m4a"])
    }

    func testNothingToRemoveWhenEveryStoredFileIsAnotherWholeBooks() {
        let stored = books["saianand"]!
        XCTAssertEqual(SharedDownloads.toRemove("avani", books: books, stored: stored, downloading: []), [])
    }

    // MARK: The row's line while a book downloads (phone test T13)

    private func file(_ name: String, _ bytes: Int) -> AudioFile { AudioFile(file: name, seconds: 600, bytes: bytes) }

    func testTheLineCountsWhatsOnThePhoneAndWhatsOnTheWay() {
        let book = [file("avani/1.m4a", 100), file("avani/2.m4a", 200), file("avani/3.m4a", 300)]
        let tasks = [1: "avani/2.m4a", 2: "avani/3.m4a"]
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: ["avani/1.m4a"], tasks: tasks,
                                              received: [1: 50, 2: 120], shown: 0), 100 + 50 + 120)
        // Before anything is received, only the file on the phone counts.
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: ["avani/1.m4a"], tasks: tasks, received: [:], shown: 0), 100)
    }

    /// Sai Anand's book has Avani's chapter VI: one task fetches it for both rows, and each row counts it once.
    func testASharedFileCountsOnceInEachRow() {
        let shared = file("avani/6.m4a", 200)
        let saianand = [file("saianand/1.m4a", 100), shared]
        let avani = [file("avani/1.m4a", 100), shared]
        let tasks = [1: "avani/6.m4a", 2: "avani/1.m4a"]
        let received = [1: 80, 2: 40]
        XCTAssertEqual(DownloadProgress.bytes(book: saianand, stored: [], tasks: tasks, received: received, shown: 0), 80)
        XCTAssertEqual(DownloadProgress.bytes(book: avani, stored: [], tasks: tasks, received: received, shown: 0), 80 + 40)
        // Two tasks for the same file (one listed again after a relaunch): the file counts once, at the most received.
        XCTAssertEqual(DownloadProgress.bytes(book: avani, stored: [], tasks: [1: "avani/6.m4a", 3: "avani/6.m4a"],
                                              received: [1: 80, 3: 30], shown: 0), 80)
    }

    /// A file that landed counts from the phone, even while its task's last report is still on the way.
    func testAFileThatLandedCountsOnce() {
        let book = [file("avani/1.m4a", 100), file("avani/2.m4a", 200)]
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: ["avani/2.m4a"], tasks: [1: "avani/2.m4a"],
                                              received: [1: 200], shown: 0), 200)
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: ["avani/2.m4a"], tasks: [:], received: [1: 200], shown: 0), 200)
    }

    /// A stopped task's bytes don't count, and don't carry over to a new task for the same file.
    func testAStoppedTaskIsDropped() {
        let book = [file("avani/1.m4a", 300)]
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: [], tasks: [:], received: [1: 150], shown: 0), 0)
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: [], tasks: [2: "avani/1.m4a"],
                                              received: [1: 150, 2: 10], shown: 0), 10)
    }

    func testTheLineNeverGoesPastTheBook() {
        let book = [file("avani/1.m4a", 100), file("avani/2.m4a", 200)]
        // A task that received more than its file's size counts the size.
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: ["avani/1.m4a"], tasks: [1: "avani/2.m4a"],
                                              received: [1: 900], shown: 0), 300)
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: [], tasks: [:], received: [:], shown: 1_000), 300)
    }

    /// A file that fails its check loses its bytes received; the line holds at what it showed.
    func testTheLineNeverGoesBack() {
        let book = [file("avani/1.m4a", 100), file("avani/2.m4a", 200)]
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: ["avani/1.m4a"], tasks: [:], received: [:], shown: 250), 250)
        XCTAssertEqual(DownloadProgress.bytes(book: book, stored: ["avani/1.m4a"], tasks: [1: "avani/2.m4a"],
                                              received: [1: 180], shown: 250), 280)
    }

    // MARK: Bytes received by task, as the store keeps them (download progress review, finding 3)

    /// A stopped task can report once more before its cancel reaches the session: that report is dropped.
    func testALateReportFromAStoppedTaskIsDropped() {
        XCTAssertEqual(DownloadProgress.merge([1: 50], [1: 80, 2: 30], running: [1]), [1: 80])
    }

    /// A listing at launch can be older than the last report: a task's count doesn't go down.
    func testALowerCountDoesntLowerATask() {
        XCTAssertEqual(DownloadProgress.merge([1: 80], [1: 60], running: [1]), [1: 80])
    }

    /// A task that landed, ended or was stopped is no longer running, and its count goes.
    func testATaskNoLongerRunningIsForgotten() {
        XCTAssertEqual(DownloadProgress.merge([1: 80, 2: 40], [:], running: [2]), [2: 40])
        XCTAssertEqual(DownloadProgress.merge([:], [3: 10], running: [3]), [3: 10])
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

    /// After the clean-up removes a dropped voice's files, its folders go too, deepest first; a folder with a file
    /// left stays, and so does the root (voices review, finding 10).
    func testEmptyFoldersAreFoundDeepestFirst() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("sv-audio-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        for d in ["old/inner", "empty", "avani"] {
            try fm.createDirectory(at: root.appendingPathComponent(d), withIntermediateDirectories: true)
        }
        try Data([1]).write(to: root.appendingPathComponent("avani/1.m4a"))
        let found = PlaybackLogic.emptyFolders(in: root)
        let names = found.map { $0.standardizedFileURL.path.replacingOccurrences(of: root.standardizedFileURL.path + "/", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
        XCTAssertEqual(Set(names), ["old/inner", "old", "empty"])
        XCTAssertLessThan(try XCTUnwrap(names.firstIndex(of: "old/inner")), try XCTUnwrap(names.firstIndex(of: "old")))
        found.forEach { try? fm.removeItem(at: $0) }
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: root.path), ["avani"])
    }
}
