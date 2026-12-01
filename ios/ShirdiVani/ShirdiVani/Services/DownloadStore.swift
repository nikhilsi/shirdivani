import Foundation

/// Recordings kept on the phone (spec 4.2). The first Play streams from R2 and downloads the chapter while it
/// plays, then the next one. Settings, Downloads keeps a voice's whole book, in the background and over Wi-Fi.
/// Files live in Application Support/Audio at their server path, marked to skip iCloud backup, so iOS doesn't
/// purge them the way it can purge Caches. A file counts only when its size matches the catalog's, so a download
/// cut short is never played. A chapter that played is on the phone, so it counts toward its voice's download.
///
/// Copied from AmritBani's DownloadStore with its downloads review fixes; a file is known by its server path
/// ("avani/11.m4a") where AmritBani uses a track number.
@Observable
final class DownloadStore {
    /// Files waiting or downloading now, one at a time, for the chapter playing.
    private(set) var downloading: Set<String> = []
    /// Bumped when a download lands or a file is removed, so screens that show storage refresh.
    private(set) var changes = 0

    private let root: URL
    /// Waiting, in order; one downloads at a time, so a stream playing keeps most of the bandwidth.
    @ObservationIgnored private var waiting: [(file: AudioFile, url: URL)] = []
    @ObservationIgnored private var active: String?
    @ObservationIgnored private var task: URLSessionDownloadTask?

    /// Files queued in the background session (Settings, Downloads), and their bytes.
    private(set) var queued: Set<String> = []
    private(set) var queuedBytes = 0
    /// The background tasks running, by task identifier: (file, bytes). Keyed by task, not file, so a late report
    /// from a stopped task can't clear a newer one (AmritBani downloads review, findings 1 and 5).
    @ObservationIgnored private var bulkTasks: [Int: (file: String, bytes: Int)] = [:]
    /// Files whose tasks are being made, shown as queued until they are.
    @ObservationIgnored private var starting: [String: Int] = [:]
    /// Tasks that ended or were stopped this run: a stale listing or a late file can't bring them back.
    @ObservationIgnored private var bulkDone: Set<Int> = []
    /// Whether each file is whole on the phone, checked once.
    @ObservationIgnored private var localKnown: [String: Bool] = [:]
    @ObservationIgnored private var background: URLSession!
    @ObservationIgnored private var backgroundDelegate: BackgroundDownloads!

    static let sessionIdentifier = "app.shirdivani.downloads"

    init() {
        root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Audio", isDirectory: true)
        // The same identifier every launch, so downloads started before the app closed report back here.
        let config = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        config.allowsExpensiveNetworkAccess = false     // a voice's book is about a gigabyte: Wi-Fi only
        config.isDiscretionary = false                  // the listener asked for it now
        config.sessionSendsLaunchEvents = true
        backgroundDelegate = BackgroundDownloads(store: self)
        background = URLSession(configuration: config, delegate: backgroundDelegate, delegateQueue: .main)
        refreshQueued()
    }

    /// Rebuild the queued list from the session: only tasks still running or waiting, less any that ended here. A
    /// task that finished while the app was closed is listed as completed before its report arrives, and must not
    /// stay queued (AmritBani downloads review, finding 1).
    ///
    /// Tasks made after the listing was asked for may be missing from it, so they're kept: the Downloads screen
    /// asks for a listing as it opens, and a download started straight away was wiped from the queued list by the
    /// listing that came back after it (step 7 simulator test; AmritBani has the same code).
    func refreshQueued() {
        let asked = Set(bulkTasks.keys)
        background.getAllTasks { [weak self] tasks in
            let live = tasks.filter { $0.state == .running || $0.state == .suspended }.compactMap { t in
                BackgroundDownloads.parse(t.taskDescription).map { (id: t.taskIdentifier, file: $0.file, bytes: $0.bytes) }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.bulkTasks = self.bulkTasks.filter { !asked.contains($0.key) }
                for t in live where !self.bulkDone.contains(t.id) { self.bulkTasks[t.id] = (t.file, t.bytes) }
                self.publishQueued()
            }
        }
    }

    private func publishQueued() {
        let files = Set(bulkTasks.values.map(\.file)).union(starting.keys)
        if files != queued { queued = files }
        queuedBytes = bulkTasks.values.reduce(0) { $0 + $1.bytes } + starting.values.reduce(0, +)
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
    /// what's worth keeping (AmritBani re-review, finding 2). Files on the phone are skipped, and so are files the
    /// background session is already fetching (downloads review, finding 5). A download running now carries on
    /// only when it's still first; otherwise it stops, and goes back in line if still wanted.
    func download(_ files: [AudioFile], baseURL: String) {
        let wanted = files.filter { localURL(for: $0) == nil && !queued.contains($0.file) }
            .compactMap { f in f.url(base: baseURL).map { (file: f, url: $0) } }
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
                landed = Self.place(temporary, at: destination)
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

    /// Move a downloaded file into place, marked to skip iCloud backup.
    /// Called from URLSession's completion off the main thread, so it touches no state.
    nonisolated private static func place(_ temporary: URL, at destination: URL) -> Bool {
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.moveItem(at: temporary, to: destination)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var target = destination
            try target.setResourceValues(values)
            return true
        } catch {
            return false
        }
    }

    // MARK: A voice's whole book, from Settings, Downloads (spec 4.2)

    /// Queue every file not on the phone in the background session, which carries on with the phone locked. The
    /// tasks are made off the main thread (AmritBani downloads review, finding 3).
    func downloadAll(_ files: [AudioFile], baseURL: String) {
        let todo = files.filter { localURL(for: $0) == nil && !queued.contains($0.file) && $0.file != active }
            .compactMap { f in f.url(base: baseURL).map { (url: $0, description: BackgroundDownloads.describe(f), file: f.file, bytes: f.bytes) } }
        guard !todo.isEmpty else { return }
        todo.forEach { starting[$0.file] = $0.bytes }
        publishQueued()
        let session = background!
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let made = todo.map { item -> (id: Int, file: String, bytes: Int) in
                let task = session.downloadTask(with: item.url)
                task.taskDescription = item.description
                task.resume()
                return (task.taskIdentifier, item.file, item.bytes)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                for m in made {
                    self.starting[m.file] = nil
                    if !self.bulkDone.contains(m.id) { self.bulkTasks[m.id] = (m.file, m.bytes) }
                }
                self.publishQueued()
            }
        }
    }

    /// Stop queued downloads of these files. A file that lands afterward is dropped.
    func stopAll(_ files: [AudioFile]) {
        let ids = Set(files.map(\.file))
        for (task, info) in bulkTasks where ids.contains(info.file) {
            bulkDone.insert(task)
            bulkTasks[task] = nil
        }
        ids.forEach { starting[$0] = nil }
        publishQueued()
        background.getAllTasks { [weak self] tasks in
            let stop = tasks.filter { BackgroundDownloads.parse($0.taskDescription).map { ids.contains($0.file) } ?? false }
            stop.forEach { $0.cancel() }
            let stopped = Set(stop.map(\.taskIdentifier))
            DispatchQueue.main.async { self?.bulkDone.formUnion(stopped) }
        }
    }

    /// Stop and delete these files.
    func removeAll(_ files: [AudioFile]) {
        stopAll(files)
        files.forEach {
            try? FileManager.default.removeItem(at: path(for: $0))
            localKnown[$0.file] = false
        }
        changes += 1
    }

    /// At launch: remove saved recordings this build no longer lists, and stop background downloads of them. Files
    /// are kept by their path on the server, so an update that moves a recording (a new copy under a new folder,
    /// a voice dropped) would otherwise leave the old file on the phone for good (AmritBani phone test round 5).
    /// `listed` is every file the build can play; it must not be empty.
    func removeUnlisted(keeping listed: Set<String>) {
        guard !listed.isEmpty else { return }
        let root = root
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let removed = PlaybackLogic.unlistedFiles(in: root, listed: listed)
                .filter { (try? FileManager.default.removeItem(at: $0)) != nil }.count
            DispatchQueue.main.async {
                if removed > 0 {
                    self?.localKnown = [:]
                    self?.changes += 1
                }
            }
        }
        // As stopAll does: a stopped task's late report is dropped, and it's no longer counted as queued.
        background.getAllTasks { [weak self] tasks in
            let stop = tasks.filter { BackgroundDownloads.parse($0.taskDescription).map { !listed.contains($0.file) } ?? false }
            stop.forEach { $0.cancel() }
            let stopped = Set(stop.map(\.taskIdentifier))
            guard !stopped.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.bulkDone.formUnion(stopped)
                stopped.forEach { self.bulkTasks[$0] = nil }
                self.publishQueued()
            }
        }
    }

    /// Space the phone can give to downloads the listener asked for.
    static var freeBytes: Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    /// A background download finished: put the file in place when it's whole and still wanted. Runs on the main
    /// queue, before the system deletes the temporary file.
    fileprivate func landed(task: Int, bytes: Int, file: String, at location: URL, status: Int?) {
        guard !bulkDone.contains(task) else { return }        // stopped or removed since
        bulkDone.insert(task)
        bulkTasks[task] = nil
        publishQueued()
        guard status == 200, let size = try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? Int, size == bytes,
              Self.place(location, at: root.appendingPathComponent(file)) else { return }
        localKnown[file] = nil          // checked again on disk next time
        changes += 1
    }

    fileprivate func ended(task: Int) {
        bulkDone.insert(task)
        if bulkTasks.removeValue(forKey: task) != nil { publishQueued() }
    }

    /// Bytes stored for these files.
    func bytesStored(_ files: [AudioFile]) -> Int {
        files.filter { localURL(for: $0) != nil }.reduce(0) { $0 + $1.bytes }
    }
}

/// The background session's delegate (spec 4.2). The session calls it on the main queue, so the file is moved
/// before its temporary copy goes. A task carries its size and file in its description, so a download started
/// before the app closed can still be put in place.
final class BackgroundDownloads: NSObject, URLSessionDownloadDelegate {
    /// iOS's completion for the session's events when it woke the app for them (AppDelegate).
    static var finishEvents: (() -> Void)?
    /// The session reported its events before iOS handed over the completion: call it when it comes (AmritBani
    /// downloads review, finding 6).
    static var eventsFinishedEarly = false
    private weak var store: DownloadStore?

    init(store: DownloadStore) {
        self.store = store
    }

    static func describe(_ f: AudioFile) -> String { "\(f.bytes) \(f.file)" }

    static func parse(_ description: String?) -> (bytes: Int, file: String)? {
        let parts = (description ?? "").split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2, let bytes = Int(parts[0]), !parts[1].isEmpty else { return nil }
        return (bytes, parts[1])
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let d = Self.parse(downloadTask.taskDescription) else { return }
        store?.landed(task: downloadTask.taskIdentifier, bytes: d.bytes, file: d.file, at: location,
                      status: (downloadTask.response as? HTTPURLResponse)?.statusCode)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        store?.ended(task: task.taskIdentifier)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        if let finish = Self.finishEvents {
            finish()
            Self.finishEvents = nil
        } else {
            Self.eventsFinishedEarly = true
        }
    }
}
