import Foundation

/// The bundled book, as scripts/build_app_data.py writes it to data/app (spec 4.1). The app's build copies
/// data/app into the bundle's Data folder. The test package compiles this same file.

nonisolated enum DataFile {
    static func decode<T: Decodable>(_ type: T.Type, at url: URL) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(contentsOf: url))
    }
}

/// data/app/index.json: the 48 readings in book order.
nonisolated struct ChapterIndex: Decodable {
    let chapters: [ChapterSummary]
}

/// One reading in the index: chapters 1 to 50, with 16-17, 18-19 and 43-44 joined, and E for the Epilogue.
nonisolated struct ChapterSummary: Decodable, Identifiable, Hashable {
    let key: String
    let order: Int
    /// The short title (data/text/titles.json, a draft for Nikhil's OK).
    let title: String
    /// As the book prints it: "Chapter XI", "Chapters XVI & XVII", "Epilogue".
    let chapterLine: String
    let units: Int
    let words: Int

    var id: String { key }

    /// The number shown in lists: "11", "16-17", or nothing for the Epilogue.
    var number: String? { key == "E" ? nil : key }
}

/// data/app/chapters/<key>.json
nonisolated struct Chapter: Decodable {
    let key: String
    let order: Int
    let title: String
    let chapterLine: String
    let units: [TextUnit]
}

/// One piece of a chapter that is read aloud, with a fixed ID such as "11.42" (spec 2, 4.1).
nonisolated struct TextUnit: Decodable, Identifiable, Hashable {
    let id: String
    let kind: Kind
    /// Which paragraph of the chapter it belongs to. Sentences of one paragraph share it.
    let paragraph: Int
    let text: String

    enum Kind: String, Decodable {
        case title, summary, heading, sentence, note, closing
    }
}

nonisolated extension Chapter {
    /// The units grouped into the book's paragraphs, in order, for the reader.
    var paragraphs: [[TextUnit]] {
        var groups: [[TextUnit]] = []
        for unit in units {
            if let last = groups.last?.last, last.paragraph == unit.paragraph, last.kind == unit.kind {
                groups[groups.count - 1].append(unit)
            } else {
                groups.append([unit])
            }
        }
        return groups
    }
}

nonisolated extension TextUnit {
    /// The book's summaries and closing lines join their parts with "--" on the page. The reader shows each
    /// part on its own line instead (NOW, notes for later steps).
    var parts: [String] {
        text.components(separatedBy: "--")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
