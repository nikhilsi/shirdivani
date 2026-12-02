import XCTest
@testable import ShirdiVaniCore

/// Spec 3.7, step 9 (#685): favorites (add, remove, the order, what's kept on the phone, an ID gone after a text
/// change) and the words the share card sends.
final class FavoritesLogicTests: XCTestCase {

    private let chapter11 = Chapter(key: "11", order: 11, title: "Sai as Sagun Brahma", chapterLine: "Chapter XI", units: [
        TextUnit(id: "11.0", kind: .title, paragraph: 0, text: "Chapter XI"),
        TextUnit(id: "11.1", kind: .heading, paragraph: 1, text: "Sai as Sagun Brahma"),
        TextUnit(id: "11.2", kind: .sentence, paragraph: 2, text: "Let us now describe Sai as Sagun Brahma."),
        TextUnit(id: "11.3", kind: .sentence, paragraph: 2, text: "Why fear when I am here?"),
        TextUnit(id: "11.4", kind: .note, paragraph: 3, text: "A note."),
        TextUnit(id: "11.5", kind: .closing, paragraph: 4, text: "Bow to Shri Sai - Peace be to all",
                 displayParts: ["Bow to Shri Sai", "Peace be to all"]),
    ])

    private func chapter(_ key: String) -> Chapter? { key == "11" ? chapter11 : nil }

    /// A defaults suite of its own, emptied before and after.
    private func freshDefaults() -> UserDefaults {
        let suite = "FavoritesLogicTests.\(name)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return d
    }

    // MARK: Adding and removing

    func testAFavoriteGoesToTheTopAndASecondToggleRemovesIt() {
        var ids: [String] = []
        ids = FavoritesLogic.toggled(ids, "11.2")
        ids = FavoritesLogic.toggled(ids, "2.10")
        XCTAssertEqual(ids, ["2.10", "11.2"])                       // the newest first, as AmritBani
        ids = FavoritesLogic.toggled(ids, "11.2")
        XCTAssertEqual(ids, ["2.10"])
        ids = FavoritesLogic.toggled(ids, "2.10")
        XCTAssertEqual(ids, [])
    }

    func testRemovingOneLeavesTheOthersInOrder() {
        let ids = FavoritesLogic.toggled(["E.3", "11.3", "2.10"], "11.3")
        XCTAssertEqual(ids, ["E.3", "2.10"])
    }

    func testOnlyProseCanBeKept() {
        XCTAssertTrue(FavoritesLogic.canKeep(.sentence))
        XCTAssertTrue(FavoritesLogic.canKeep(.note))
        XCTAssertTrue(FavoritesLogic.canKeep(.closing))
        XCTAssertFalse(FavoritesLogic.canKeep(.title))
        XCTAssertFalse(FavoritesLogic.canKeep(.summary))
        XCTAssertFalse(FavoritesLogic.canKeep(.heading))
    }

    // MARK: Kept on the phone

    func testFavoritesSurviveBeingSavedAndReadBack() {
        let d = freshDefaults()
        XCTAssertEqual(FavoritesLogic.load(from: d), [])            // nothing saved yet
        FavoritesLogic.save(["16-17.4", "11.3", "E.2"], to: d)
        XCTAssertEqual(FavoritesLogic.load(from: d), ["16-17.4", "11.3", "E.2"])
        FavoritesLogic.save([], to: d)
        XCTAssertEqual(FavoritesLogic.load(from: d), [])
    }

    func testSomethingElseUnderTheKeyReadsAsNoFavorites() {
        let d = freshDefaults()
        d.set("not a list", forKey: FavoritesLogic.defaultsKey)
        XCTAssertEqual(FavoritesLogic.load(from: d), [])
        d.set([1, 2], forKey: FavoritesLogic.defaultsKey)
        XCTAssertEqual(FavoritesLogic.load(from: d), [])
    }

    // MARK: Looking a favorite up

    func testAFavoriteInTheBookIsFoundWithItsChapter() {
        guard case .found(let key, let line, let unit) = FavoritesLogic.entry("11.3", chapter: chapter) else {
            return XCTFail("11.3 is in chapter 11")
        }
        XCTAssertEqual(key, "11")
        XCTAssertEqual(line, "Chapter XI")
        XCTAssertEqual(unit.text, "Why fear when I am here?")
    }

    func testAnIDGoneFromItsChapterIsMissingWithTheChapterLine() {
        XCTAssertEqual(FavoritesLogic.entry("11.99", chapter: chapter), .missing(id: "11.99", chapterLine: "Chapter XI"))
    }

    func testAnIDInNoChapterIsMissingWithoutALine() {
        XCTAssertEqual(FavoritesLogic.entry("60.1", chapter: chapter), .missing(id: "60.1", chapterLine: nil))
        XCTAssertEqual(FavoritesLogic.entry("nonsense", chapter: chapter), .missing(id: "nonsense", chapterLine: nil))
        XCTAssertEqual(FavoritesLogic.entry("", chapter: chapter), .missing(id: "", chapterLine: nil))
    }

    // MARK: The share card's words

    func testTheSharedTextIsTheSentenceWhereItIsAndTheApp() {
        let unit = chapter11.units[3]
        XCTAssertEqual(FavoritesLogic.shareText(unit, chapterLine: "Chapter XI", bookName: "Shri Sai Satcharitra",
                                                sharedFrom: "Shared from ShirdiVani"),
                       "Why fear when I am here?\nShri Sai Satcharitra, Chapter XI\n\nShared from ShirdiVani")
    }

    func testTheClosingLineKeepsItsLinesOnTheCard() {
        let closing = chapter11.units[5]
        XCTAssertEqual(FavoritesLogic.cardWords(closing), "Bow to Shri Sai\nPeace be to all")
        XCTAssertEqual(FavoritesLogic.shareText(closing, chapterLine: "Chapter XI", bookName: "Shri Sai Satcharitra",
                                                sharedFrom: "Shared from ShirdiVani"),
                       "Bow to Shri Sai\nPeace be to all\nShri Sai Satcharitra, Chapter XI\n\nShared from ShirdiVani")
    }

    func testTheMenuNamesASentenceByItsFirstWords() {
        let long = TextUnit(id: "11.9", kind: .sentence, paragraph: 2,
                            text: "One two three four five six seven eight nine ten eleven.")
        XCTAssertEqual(FavoritesLogic.menuLabel(long), "One two three four five six seven eight nine\u{2026}")
        XCTAssertEqual(FavoritesLogic.menuLabel(chapter11.units[3]), "Why fear when I am here?")
        XCTAssertEqual(FavoritesLogic.menuLabel(chapter11.units[5]), "Bow to Shri Sai Peace be to all")
    }

    func testMenuLabelsThatWouldMatchGetMoreWords() {
        let a = TextUnit(id: "5.33", kind: .sentence, paragraph: 9,
                         text: "The carts were loosened in the open court-yard of Khandoba\u{2019}s temple.")
        let b = TextUnit(id: "5.34", kind: .sentence, paragraph: 9,
                         text: "The carts were loosened in the open court-yard of Khandoba\u{2019}s temple, and the members of the party descended one by one.")
        let c = TextUnit(id: "5.35", kind: .sentence, paragraph: 9, text: "Bhagat Mhalsapati saw the young Fakir.")
        XCTAssertEqual(FavoritesLogic.menuLabel(a), FavoritesLogic.menuLabel(b))
        let labels = FavoritesLogic.menuLabels([a, b, c])
        XCTAssertEqual(labels[0], "The carts were loosened in the open court-yard of Khandoba\u{2019}s temple.")
        XCTAssertEqual(labels[1], "The carts were loosened in the open court-yard of Khandoba\u{2019}s temple, and\u{2026}")
        XCTAssertEqual(labels[2], "Bhagat Mhalsapati saw the young Fakir.")
        XCTAssertEqual(Set(labels).count, 3)
        // Labels that already differ keep nine words.
        XCTAssertEqual(FavoritesLogic.menuLabels([b, c])[0], FavoritesLogic.menuLabel(b))
    }

    func testIdenticalWholeSentencesDontLoop() {
        let a = TextUnit(id: "1.1", kind: .sentence, paragraph: 1, text: "Same words.")
        let b = TextUnit(id: "1.2", kind: .sentence, paragraph: 1, text: "Same words.")
        XCTAssertEqual(FavoritesLogic.menuLabels([a, b]), ["Same words.", "Same words."])
    }

    /// No paragraph in the book shows two sentences with the same label, unless the sentences are the same.
    func testNoParagraphInTheBookHasTwoMatchingLabels() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let dir = url.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.json").path) else {
            throw XCTSkip("data/app isn't built.")
        }
        let index = try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
        XCTAssertEqual(index.chapters.count, 48)
        for summary in index.chapters {
            let chapter = try DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(summary.key).json"))
            for (_, units) in Dictionary(grouping: chapter.units.filter { FavoritesLogic.canKeep($0.kind) }, by: \.paragraph) {
                let labels = FavoritesLogic.menuLabels(units)
                for (i, label) in labels.enumerated() {
                    for j in labels.indices where j > i && labels[j] == label {
                        XCTAssertEqual(units[i].text, units[j].text, "\(units[i].id) and \(units[j].id)")
                    }
                }
            }
        }
    }

    // MARK: The real book

    /// Every chapter has something to keep, and every keepable unit's ID finds itself again.
    func testEveryKeepableUnitInTheBookIsFound() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let dir = url.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.json").path) else {
            throw XCTSkip("data/app isn't built.")
        }
        let index = try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
        var chapters: [String: Chapter] = [:]
        for summary in index.chapters {
            chapters[summary.key] = try DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(summary.key).json"))
        }
        var kept = 0
        for c in chapters.values {
            let keepable = c.units.filter { FavoritesLogic.canKeep($0.kind) }
            XCTAssertFalse(keepable.isEmpty, "chapter \(c.key) has nothing to keep")
            for unit in keepable {
                guard case .found(let key, _, let found) = FavoritesLogic.entry(unit.id, chapter: { chapters[$0] }) else {
                    return XCTFail("\(unit.id) wasn't found")
                }
                XCTAssertEqual(key, c.key)
                XCTAssertEqual(found.id, unit.id)
                kept += 1
            }
        }
        XCTAssertGreaterThan(kept, 5000)
    }
}
