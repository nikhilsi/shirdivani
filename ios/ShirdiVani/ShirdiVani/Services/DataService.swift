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
    @ObservationIgnored private var searchTask: Task<SearchLogic, Never>?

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
        var catalog = try? DataFile.decode(VoiceCatalog.self, at: dir.appendingPathComponent("voices.json"))
        #if DEBUG
        // Test aid: "-SVBaseURL <url>" plays the recordings from another address. The UI tests give the Simulator the
        // Mac's own copies, file:///<repo>/data/raw/copies/ (the same files as audio.shirdivani.app, by size and
        // sha1), so no walk-through depends on the network (#719; AmritBani's -ABBaseURL).
        if let base = UserDefaults.standard.string(forKey: "SVBaseURL") { catalog?.baseUrl = base }
        #endif
        voices = catalog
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

    /// Decode the chapters and timings not cached yet off the main thread, then cache them. A random passage reads
    /// the whole book at once (48 chapters and 48 timings, about 1.5 MB of JSON), which on the main thread held up
    /// the first tap (parayan review finding 7). After this, chapter(key:) and timings(voice:key:) are cache hits.
    func preload(chapters keys: [String], timings pairs: [(key: String, voice: String)]) async {
        guard let dir = dataURL else { return }
        let chapterKeys = keys.filter { chapterCache[$0] == nil }
        let timingKeys = pairs.map { "\($0.voice)/\($0.key)" }.filter { timingsCache[$0] == nil }
        guard !chapterKeys.isEmpty || !timingKeys.isEmpty else { return }
        let (chapters, timings) = await Task.detached(priority: .userInitiated) {
            var chapters: [String: Chapter] = [:]
            var timings: [String: [TimingEntry]] = [:]
            for key in chapterKeys {
                chapters[key] = try? DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(key).json"))
            }
            for key in timingKeys {
                timings[key] = (try? DataFile.decode(ChapterTimings.self, at: dir.appendingPathComponent("timings/\(key).json")))?.entries
            }
            return (chapters, timings)
        }.value
        chapterCache.merge(chapters) { cached, _ in cached }
        timingsCache.merge(timings) { cached, _ in cached }
    }

    /// Search over the whole book (spec 3.1; #718), built once, the first time the search bar is tapped. The
    /// chapters decode off the main thread into the cache (preload), so opening a result needs no decoding, and the
    /// words are gathered off the main thread too.
    func searchLogic() async -> SearchLogic {
        if let searchTask { return await searchTask.value }
        guard let index else { return SearchLogic(index: ChapterIndex(chapters: []), chapters: []) }
        let task = Task { () -> SearchLogic in
            let keys = index.chapters.map(\.key)
            await preload(chapters: keys, timings: [])
            let chapters = keys.compactMap { chapterCache[$0] }
            return await Task.detached(priority: .userInitiated) { SearchLogic(index: index, chapters: chapters) }.value
        }
        searchTask = task
        return await task.value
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
