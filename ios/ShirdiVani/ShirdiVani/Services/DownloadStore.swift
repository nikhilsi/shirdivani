import Foundation

/// Recordings kept on the phone (spec 4.2). The first Play streams from R2 and downloads the chapter while it
/// plays, then the next one. Files live in Application Support/Audio at their server path, marked to skip
/// iCloud backup, so iOS doesn't purge them the way it can purge Caches. A file counts only when its size
/// matches the catalog's, so a download cut short is never played.
///
/// Copied from AmritBani's DownloadStore, its one-at-a-time downloads only. Whole-voice downloads from Settings
/// (a background session, Wi-Fi only) and the launch clean-up arrive with the voices in step 7 (#683).
@Observable
final class DownloadStore {
    /// Files waiting or downloading now.
    private(set) var downloading: Set<String> = []
    /// Bumped when a download lands, so screens that show storage refresh.
    private(set) var changes = 0

    private let root: URL
    /// Waiting, in order; one downloads at a time, so a stream playing keeps most of the bandwidth.
    @ObservationIgnored private var waiting: [(file: AudioFile, url: URL)] = []
    @ObservationIgnored private var active: String?
    @ObservationIgnored private var task: URLSessionDownloadTask?
    /// Whether each file is whole on the phone, checked once.
    @ObservationIgnored private var localKnown: [String: Bool] = [:]

    init() {
        root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Audio", isDirectory: true)
    }

    private func path(for file: AudioFile) -> URL {
        root.appendingPathComponent(file.file)
    }

    /// The file on the phone, when it's fully downloaded.
    func localURL(for file: AudioFile) -> URL? {
        let url = path(for: file)
        if let known = localKnown[file.file] { return known ? url : nil }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
        localKnown[file.file] = size == file.bytes
        return size == file.bytes ? url : nil
    }

    /// Download these files, in this order, in place of whatever was waiting: what the listener plays now is
    /// what's worth keeping (AmritBani re-review, finding 2). Files on the phone are skipped. A download running
    /// now carries on only when it's still first; otherwise it stops, and goes back in line if still wanted.
    func download(_ files: [AudioFile], baseURL: String) {
        let wanted = files.filter { localURL(for: $0) == nil }.compactMap { f in f.url(base: baseURL).map { (file: f, url: $0) } }
        if let active, wanted.first?.file.file != active {
            task?.cancel()          // its completion clears `active` and starts the next one
        }
        waiting = wanted.filter { $0.file.file != active || task?.state == .canceling }
        downloading = Set(waiting.map(\.file.file) + (active.map { [$0] } ?? []))
        startNext()
    }

    private func startNext() {
        guard active == nil, !waiting.isEmpty else { return }
        let (file, url) = waiting.removeFirst()
        active = file.file
        downloading.insert(file.file)
        let destination = path(for: file)
        let expected = file.bytes
        let task = URLSession.shared.downloadTask(with: url) { [weak self] temporary, response, error in
            // The temporary file is deleted when this returns, so move it here.
            var landed = false
            if let temporary, error == nil, (response as? HTTPURLResponse)?.statusCode == 200,
               let size = try? FileManager.default.attributesOfItem(atPath: temporary.path)[.size] as? Int, size == expected {
                do {
                    let fm = FileManager.default
                    try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
                    try fm.moveItem(at: temporary, to: destination)
                    var values = URLResourceValues()
                    values.isExcludedFromBackup = true
                    var target = destination
                    try target.setResourceValues(values)
                    landed = true
                } catch {
                    landed = false
                }
            }
            let done = landed
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.active = nil
                self.task = nil
                self.downloading = Set(self.waiting.map(\.file.file))
                if done {
                    self.localKnown[file.file] = true
                    self.changes += 1
                }
                self.startNext()
            }
        }
        self.task = task
        task.resume()
    }
}
