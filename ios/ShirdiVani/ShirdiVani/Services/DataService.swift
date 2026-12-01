import Foundation

/// Reads the bundled book (spec 4.1). The index loads at launch, off the main thread. A chapter loads when
/// it is opened and stays cached.
@Observable
class DataService {
    private(set) var index: ChapterIndex?
    private(set) var loadError: String?
    /// The voices and their recordings (data/app/voices.json). Nil in a text-only build: the reader still works.
    private(set) var voices: VoiceCatalog?

    var isLoaded: Bool { index != nil }

    private let dataURL: URL?
    @ObservationIgnored private var chapterCache: [String: Chapter] = [:]
    @ObservationIgnored private var timingsCache: [String: [TimingEntry]] = [:]

    init() {
        dataURL = Bundle.main.resourceURL?.appendingPathComponent("Data", isDirectory: true)
        Task { await load() }
    }

    @MainActor
    private func load() async {
        guard let dir = dataURL, FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.json").path) else {
            loadError = String(localized: "The book is missing from this build.")
            return
        }
        do {
            index = try await Task.detached(priority: .userInitiated) {
                try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
            }.value
        } catch {
            loadError = String(localized: "The book couldn't be read: \(error.localizedDescription)")
        }
        voices = try? DataFile.decode(VoiceCatalog.self, at: dir.appendingPathComponent("voices.json"))
    }

    /// A voice's timings for a chapter, cached. Empty when there are none: the chapter plays without the highlight.
    func timings(voice: String, key: String) -> [TimingEntry] {
        let cacheKey = "\(voice)/\(key)"
        if let cached = timingsCache[cacheKey] { return cached }
        guard let dir = dataURL,
              let t = try? DataFile.decode(ChapterTimings.self, at: dir.appendingPathComponent("timings/\(voice)/\(key).json"))
        else { return [] }
        timingsCache[cacheKey] = t.entries
        return t.entries
    }

    func summary(key: String) -> ChapterSummary? {
        index?.chapters.first { $0.key == key }
    }

    func chapter(key: String) -> Chapter? {
        if let cached = chapterCache[key] { return cached }
        guard let dir = dataURL,
              let chapter = try? DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(key).json"))
        else { return nil }
        chapterCache[key] = chapter
        return chapter
    }
}
