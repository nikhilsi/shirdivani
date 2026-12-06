import CryptoKit
import XCTest
@testable import ShirdiVaniCore

/// Family voices (#694, docs/family-voice-spec.md F1): FamilyTiming.swift and Difflib.swift time a recording exactly as
/// scripts/time_readings.py and scripts/word_timings.py do, row for row.
///
/// - On this Mac, with data/raw: every committed timing file (6 voices, 48 chapters) is made again from its transcript
///   and must equal data/timings/<voice>/<key>.json in every entry's id, start, end, passed and words.
/// - Anywhere: the fixtures in ios/ShirdiVaniTests/Fixtures/FamilyTiming, made by the Python (make_fixtures.py there):
///   Avani Pandya's chapter XI, small made-up chapters for the edge rules, and difflib's blocks and ratio, words, fold,
///   cost, read_heard and round(x, 2) on picked and random inputs.
///
/// Numbers are compared exactly, never within a tolerance.
final class FamilyTimingTests: XCTestCase {

    private static let repo: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }      // .../Tests/ShirdiVaniCoreTests/file -> repo root
        return url
    }()
    private static let fixtures = repo.appendingPathComponent("ios/ShirdiVaniTests/Fixtures/FamilyTiming")

    /// A timing file as time_readings.py and word_timings.py write it.
    private struct TimingFile: Decodable {
        let text: String
        let timings: [TimingEntry]
    }

    private func decode<T: Decodable>(_ type: T.Type, _ url: URL) throws -> T {
        try DataFile.decode(type, at: url)
    }

    private func json(_ name: String) throws -> Any {
        try JSONSerialization.jsonObject(with: Data(contentsOf: Self.fixtures.appendingPathComponent(name)))
    }

    /// Where two timing lists first differ, for the failure message.
    private static func firstDifference(_ got: [TimingEntry], _ want: [TimingEntry]) -> String? {
        func show(_ e: TimingEntry?) -> String {
            guard let e else { return "nothing" }
            return "\(e.id) start \(e.start) end \(e.end) passed \(e.passed) words \(e.words.map { "\($0)" } ?? "none")"
        }
        if got == want { return nil }
        let k = (0..<min(got.count, want.count)).first { got[$0] != want[$0] } ?? min(got.count, want.count)
        return "entry \(k): got \(show(k < got.count ? got[k] : nil)), want \(show(k < want.count ? want[k] : nil))"
    }

    /// time_readings.text_hash: which text a timing file was made for.
    private static func textHash(_ units: [TextUnit]) -> String {
        let text = units.map { $0.id + "\t" + $0.text }.joined(separator: "\n")
        return Insecure.SHA1.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16).description
    }

    // MARK: Every committed timing file (this Mac)

    func testEveryCommittedTimingFileIsMadeAgainExactly() throws {
        let raw = Self.repo.appendingPathComponent("data/raw/transcripts-copies")
        let app = Self.repo.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: raw.path) else {
            throw XCTSkip("data/raw/transcripts-copies isn't here (a clean checkout), so the 288 committed timings "
                          + "can't be made again; the fixture tests check the port.")
        }
        guard FileManager.default.fileExists(atPath: app.appendingPathComponent("index.json").path) else {
            throw XCTSkip("data/app isn't built. Run scripts/build_app_data.py first.")
        }
        let timings = Self.repo.appendingPathComponent("data/timings")
        let voices = try FileManager.default.contentsOfDirectory(atPath: timings.path)
            .filter { (try? timings.appendingPathComponent($0).resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted()
        let keys = try decode(ChapterIndex.self, app.appendingPathComponent("index.json")).chapters.map(\.key)
        let chapters = try Dictionary(uniqueKeysWithValues: keys.map {
            ($0, try decode(Chapter.self, app.appendingPathComponent("chapters/\($0).json")).units)
        })
        let jobs = voices.flatMap { v in keys.map { (v, $0) } }
            .filter { FileManager.default.fileExists(atPath: timings.appendingPathComponent("\($0.0)/\($0.1).json").path) }

        // Each chapter is timed on its own, so they run side by side; results are kept by job.
        let results = Results(count: jobs.count)
        DispatchQueue.concurrentPerform(iterations: jobs.count) { n in
            let (voice, key) = jobs[n]
            let outcome: String?
            do {
                let want = try DataFile.decode(TimingFile.self, at: timings.appendingPathComponent("\(voice)/\(key).json"))
                let units = chapters[key]!
                if want.text != Self.textHash(units) {
                    outcome = "made for other text than data/app/chapters/\(key).json: rebuild the timings first"
                } else {
                    let transcript = try String(contentsOf: raw.appendingPathComponent("\(voice)/\(key).txt"), encoding: .utf8)
                    let got = try FamilyTiming.time(units: units, heard: FamilyTiming.readHeard(transcript))
                    outcome = Self.firstDifference(got, want.timings)
                }
            } catch {
                outcome = "\(error)"
            }
            results.set(n, outcome.map { "\(voice)/\(key): \($0)" })
        }
        let differ = results.all.compactMap { $0 }
        print("FamilyTiming: \(jobs.count - differ.count) of \(jobs.count) committed timing files made again exactly")
        XCTAssertEqual(jobs.count, 288, "6 voices x 48 chapters")
        XCTAssertEqual(differ, [], "\(differ.count) of \(jobs.count) differ")
    }

    /// Results written from several threads.
    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String?]
        init(count: Int) { values = Array(repeating: nil, count: count) }
        func set(_ i: Int, _ v: String?) { lock.withLock { values[i] = v } }
        var all: [String?] { lock.withLock { values } }
    }

    // MARK: Chapters (fixtures)

    private func timeFixture(_ dir: URL) throws -> (got: [TimingEntry], want: [TimingEntry]) {
        let units = try decode(Chapter.self, dir.appendingPathComponent("chapter.json")).units
        let transcript = try String(contentsOf: dir.appendingPathComponent("transcript.txt"), encoding: .utf8)
        let want = try decode(TimingFile.self, dir.appendingPathComponent("expected.json"))
        XCTAssertEqual(want.text, Self.textHash(units), "\(dir.lastPathComponent): expected.json was made for other text")
        return (try FamilyTiming.time(units: units, heard: FamilyTiming.readHeard(transcript)), want.timings)
    }

    /// Avani Pandya's chapter XI: the Mac's transcript gives the committed timings (102 units lit, 94 of 95 lit
    /// sentences with word times).
    func testChapterElevenGivesTheCommittedTimings() throws {
        let (got, want) = try timeFixture(Self.fixtures.appendingPathComponent("avani-11"))
        XCTAssertNil(Self.firstDifference(got, want))
        XCTAssertEqual(got.count, 102)
        XCTAssertEqual(got.filter(\.passed).count, 102)
        XCTAssertEqual(got.filter { $0.words != nil }.count, 94)
    }

    /// The made-up chapters, one per edge rule (each chapter.json says which): an aarti after the closing line, unheard
    /// and garbled headings, a reader's own prayer first, a sentence read twice, nothing heard, one heard word, numbers
    /// and glosses, sentences out of order, starts that don't rise, half-heard sentences, a gap too big to fill, the
    /// book name in pieces, one long heard word, and heard words overlapping.
    func testMadeUpChaptersGiveThePythonsTimings() throws {
        let cases = Self.fixtures.appendingPathComponent("cases")
        let names = try FileManager.default.contentsOfDirectory(atPath: cases.path).filter { !$0.hasPrefix(".") }.sorted()
        XCTAssertEqual(names.count, 14)
        for name in names {
            let (got, want) = try timeFixture(cases.appendingPathComponent(name))
            XCTAssertNil(Self.firstDifference(got, want), name)
        }
    }

    /// Nothing heard: every unit dark, at 0.
    func testAnEmptyTranscriptLeavesEveryUnitDarkAtZero() throws {
        let units = try decode(Chapter.self, Self.fixtures.appendingPathComponent("cases/empty-transcript/chapter.json")).units
        let got = try FamilyTiming.time(units: units, heard: [])
        XCTAssertEqual(got.map(\.id), units.map(\.id))
        XCTAssertTrue(got.allSatisfy { !$0.passed && $0.start == 0 && $0.end == 0 && $0.words == nil })
    }

    /// Heard words overlapping before a unit whose head went unmatched (one heard "25,000" is three words at 3.2 s):
    /// every pause before it is negative, so no pause is a candidate, and the unit starts at its first good word.
    /// time_readings.py raised here and the port threw TimingError, so the chapter lost its whole timing; both now
    /// time it, the same way.
    func testOverlappingHeardWordsStartTheUnitAtItsFirstGoodWord() throws {
        let dir = Self.fixtures.appendingPathComponent("cases/overlapping-words")
        let (got, want) = try timeFixture(dir)
        XCTAssertNil(Self.firstDifference(got, want))
        let heard = FamilyTiming.readHeard(try String(contentsOf: dir.appendingPathComponent("transcript.txt"), encoding: .utf8))
        // 5.3, "Nine zero coins were left in his bag.": "nine" went unmatched, so its first good word is "zero",
        // the last of the three words heard for "25,000".
        let zero = try XCTUnwrap(heard.first { $0.word == "zero" })
        let unit = try XCTUnwrap(got.first { $0.id == "5.3" })
        XCTAssertTrue(unit.passed)
        XCTAssertEqual(unit.start, zero.start)
        XCTAssertEqual(unit.start, 3.2)
    }

    /// Heard words in another order give the same timings: they're sorted by start first, as read_heard sorts them.
    /// The sort is stable, so words that start together (one heard "25" is "twenty five") keep their order.
    func testHeardWordsInAnotherOrderGiveTheSameTimings() throws {
        let dir = Self.fixtures.appendingPathComponent("avani-11")
        let units = try decode(Chapter.self, dir.appendingPathComponent("chapter.json")).units
        let heard = FamilyTiming.readHeard(try String(contentsOf: dir.appendingPathComponent("transcript.txt"), encoding: .utf8))
        var groups: [[FamilyTiming.HeardWord]] = []
        for w in heard {
            if groups.last?.first?.start == w.start { groups[groups.count - 1].append(w) } else { groups.append([w]) }
        }
        var rng = SystemRandomNumberGenerator()
        groups.shuffle(using: &rng)
        let shuffled = groups.flatMap { $0 }
        XCTAssertNotEqual(shuffled, heard)
        XCTAssertEqual(try FamilyTiming.time(units: units, heard: shuffled), try FamilyTiming.time(units: units, heard: heard))
    }

    /// A cancelled timing stops with CancellationError: a bad recording can take seconds.
    func testACancelledTimingStops() async throws {
        let dir = Self.fixtures.appendingPathComponent("avani-11")
        let units = try decode(Chapter.self, dir.appendingPathComponent("chapter.json")).units
        let heard = FamilyTiming.readHeard(try String(contentsOf: dir.appendingPathComponent("transcript.txt"), encoding: .utf8))
        let task = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }      // cancelled before it starts, so the check can't race it
            return try FamilyTiming.time(units: units, heard: heard)
        }
        do {
            _ = try await task.value
            XCTFail("a cancelled timing finished")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    // MARK: The recognizer's runs

    /// Runs are written as transcribe.swift writes them: trimmed of spaces and tabs, empty ones left out, the times to
    /// two decimals.
    func testRunsAreWrittenAsTranscribeSwiftWritesThem() {
        let runs = [FamilyTiming.Run(text: " Chapter", start: 0.96, end: 1.74), FamilyTiming.Run(text: " \t", start: 1.7, end: 1.8),
                    FamilyTiming.Run(text: "11 ", start: 1.74, end: 2.1), FamilyTiming.Run(text: "Sai,", start: 4.324999, end: 4.98),
                    FamilyTiming.Run(text: "Baba’s", start: 5.005, end: 5.6)]
        XCTAssertEqual(FamilyTiming.timingsLine(runs), "Chapter@0.96-1.74 11@1.74-2.10 Sai,@4.32-4.98 Baba’s@5.00-5.60")
        XCTAssertEqual(FamilyTiming.heard(runs: runs).map(\.word), ["chapter", "eleven", "sai", "baba's"])
        XCTAssertEqual(FamilyTiming.heard(runs: runs).map(\.start), [0.96, 1.74, 4.32, 5.0])
    }

    /// Chapter XI from the transcript's runs gives what its text gives.
    func testChapterElevenFromRunsGivesTheSameTimings() throws {
        let dir = Self.fixtures.appendingPathComponent("avani-11")
        let units = try decode(Chapter.self, dir.appendingPathComponent("chapter.json")).units
        let transcript = try String(contentsOf: dir.appendingPathComponent("transcript.txt"), encoding: .utf8)
        var runs: [FamilyTiming.Run] = []
        for line in transcript.components(separatedBy: "\n") where line.hasPrefix("   timings: ") {
            let tokens = line.dropFirst("   timings: ".count).components(separatedBy: " ")
            // Each result's text follows the previous result's timings on the same line; it has no "@".
            for token in tokens where token.contains("@") {
                let at = token.lastIndex(of: "@")!
                let times = token[token.index(after: at)...].split(separator: "-")
                runs.append(FamilyTiming.Run(text: String(token[..<at]), start: Double(times[0])!, end: Double(times[1])!))
            }
        }
        XCTAssertGreaterThan(runs.count, 1500)
        XCTAssertEqual(FamilyTiming.heard(runs: runs), FamilyTiming.readHeard(transcript))
        XCTAssertEqual(try FamilyTiming.time(units: units, runs: runs),
                       try decode(TimingFile.self, dir.appendingPathComponent("expected.json")).timings)
    }

    // MARK: The parts, against the Python

    /// difflib.SequenceMatcher's matching blocks and ratio, letters and word ids, autojunk on and off, with sequences of
    /// 200 or more for the popular-element rule.
    func testDifflibMatchesPython() throws {
        let cases = try XCTUnwrap(json("difflib.json") as? [[String: Any]])
        XCTAssertGreaterThan(cases.count, 200)
        var popular = 0
        for (n, c) in cases.enumerated() {
            let autojunk = c["autojunk"] as! Bool
            let want = (c["blocks"] as! [[Int]]).map { Difflib.Block(a: $0[0], b: $0[1], size: $0[2]) }
            let ratio = Double(c["ratio"] as! String)!
            if c["kind"] as! String == "letters" {
                let a = Array((c["a"] as! String).utf8), b = Array((c["b"] as! String).utf8)
                XCTAssertEqual(Difflib.matchingBlocks(a, b, autojunk: autojunk), want, "case \(n)")
                XCTAssertEqual(Difflib.ratio(a, b, autojunk: autojunk), ratio, "case \(n)")
                if autojunk && b.count >= 200 { popular += 1 }
            } else {
                let a = c["a"] as! [Int], b = c["b"] as! [Int]
                XCTAssertEqual(Difflib.matchingBlocks(a, b, autojunk: autojunk), want, "case \(n)")
                XCTAssertEqual(Difflib.ratio(a, b, autojunk: autojunk), ratio, "case \(n)")
                if autojunk && b.count >= 200 { popular += 1 }
            }
        }
        XCTAssertGreaterThan(popular, 10, "cases long enough for autojunk")
    }

    /// words (numbers, ordinals, Roman numerals, apostrophes, letters outside ASCII), fold, cost (a long word for
    /// autojunk), read_heard (odd pieces, other digits and spaces, the sort) and round(x, 2) (halves included).
    func testWordsFoldCostReadHeardAndRoundingMatchPython() throws {
        let f = try XCTUnwrap(json("words.json") as? [String: Any])
        for c in f["words"] as! [[String: Any]] {
            XCTAssertEqual(FamilyTiming.words(c["text"] as! String, romans: c["romans"] as! Bool), c["words"] as! [String],
                           "\(c["text"]!) romans \(c["romans"]!)")
        }
        for c in f["fold"] as! [[String: String]] {
            XCTAssertEqual(String(decoding: FamilyTiming.fold(Array(c["word"]!.utf8)), as: UTF8.self), c["fold"]!, c["word"]!)
        }
        for c in f["cost"] as! [[String: String]] {
            XCTAssertEqual(FamilyTiming.cost(Array(c["a"]!.utf8), Array(c["b"]!.utf8)), Double(c["cost"]!)!, "\(c["a"]!) \(c["b"]!)")
        }
        for c in f["read_heard"] as! [[String: Any]] {
            let want = (c["heard"] as! [[String]]).map { FamilyTiming.HeardWord(word: $0[0], start: Double($0[1])!, end: Double($0[2])!) }
            XCTAssertEqual(FamilyTiming.readHeard(c["transcript"] as! String), want, c["transcript"] as! String)
        }
        for pair in f["round"] as! [[String]] {
            let x = Double(pair[0])!, want = Double(pair[1])!
            let got = FamilyTiming.round2(x)
            XCTAssertTrue(got == want && got.sign == want.sign, "round(\(pair[0]), 2): got \(got), want \(pair[1])")
        }
    }

    /// longest_rising: strictly rising, so of two equal starts only the later unit is kept, as the Python's bisect_left keeps it.
    func testLongestRisingIsStrict() {
        XCTAssertEqual(FamilyTiming.longestRising([]), [])
        XCTAssertEqual(FamilyTiming.longestRising([(0, 1), (1, 1)]), [1])
        XCTAssertEqual(FamilyTiming.longestRising([(0, 1), (1, 5), (2, 2), (3, 3)]), [0, 2, 3])
        XCTAssertEqual(FamilyTiming.longestRising([(4, 3), (5, 1), (6, 2)]), [5, 6])
    }
}
