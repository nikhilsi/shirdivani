import CryptoKit
import Foundation
import os

/// Recordings kept on the phone (spec 4.2). The first Play streams from R2 and downloads the chapter while it
/// plays, then the next one. Settings, Downloads keeps a voice's whole book, in the background and over Wi-Fi.
/// Files live in Application Support/Audio at their server path, marked to skip iCloud backup, so iOS doesn't
/// purge them the way it can purge Caches. A download is kept only when its size and sha1 match the catalog's, so a
/// download cut short or a different copy is never played (voices review, finding 5); a file already on the phone
/// counts when its size matches. A chapter that played is on the phone, so it counts toward its voice's download.
/// Voices share the recordings that fill in for chapters a voice lacks, so a voice's download is kept as a request
/// by voice: Stop and Remove leave another voice's files alone (voices review, finding 1).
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
    /// Files whose tasks are being made, shown as queued until they are: their bytes, and which call of
    /// downloadAll is making them.
    @ObservationIgnored private var starting: [String: (bytes: Int, batch: Int)] = [:]
    @ObservationIgnored private var batches = 0
    /// Tasks that ended or were stopped this run: a stale listing or a late file can't bring them back.
    @ObservationIgnored private var bulkDone: Set<Int> = []
    /// Bytes received so far by the background tasks running, by task identifier, a few times a second from the
    /// session's queue (phone test T13). A task's entry goes when it lands, ends or is stopped, and when the queue
    /// is rebuilt, so a file that landed counts once, from the phone.
    private var received: [Int: Int] = [:]
    /// What each voice's row showed last in this download, so the line never goes back.
    @ObservationIgnored private var shown: [String: Int] = [:]
    /// Whether each file is whole on the phone, checked once.
    @ObservationIgnored private var localKnown: [String: Bool] = [:]
    /// The voices whose whole book was asked for and still has files downloading, with their books' files. Kept
    /// across launches, as the background session's tasks are (voices review, finding 1).
    private(set) var requests: [String: Set<String>] {
        didSet { UserDefaults.standard.set(requests.mapValues { Array($0).sorted() }, forKey: "downloadRequests") }
    }
    /// The session has listed its tasks once this launch, so a request with nothing queued has really finished.
    @ObservationIgnored private var listedOnce = false
    @ObservationIgnored private var background: URLSession!
    @ObservationIgnored private var backgroundDelegate: BackgroundDownloads!

    static let sessionIdentifier = "app.shirdivani.downloads"

    /// Where the recordings on the phone are kept.
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Audio", isDirectory: true)
    }

    init() {
        root = Self.folder
        requests = ((UserDefaults.standard.dictionary(forKey: "downloadRequests") as? [String: [String]]) ?? [:]).mapValues(Set.init)
        // The same identifier every launch, so downloads started before the app closed report back here.
        let config = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        config.allowsExpensiveNetworkAccess = false     // a voice's book is about a gigabyte: Wi-Fi only
        config.isDiscretionary = false                  // the listener asked for it now
        config.sessionSendsLaunchEvents = true
        backgroundDelegate = BackgroundDownloads(store: self)
        // Its own queue, so checking a landed file's sha1 doesn't hold up the screen; state changes on the main queue.
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
        background = URLSession(configuration: config, delegate: backgroundDelegate, delegateQueue: queue)
        refreshQueued()
    }

    /// Rebuild the queued list from the session: only tasks still running or waiting, less any that ended here. A
    /// task that finished while the app was closed is listed as completed before its report arrives, and must not
    /// stay queued (AmritBani downloads review, finding 1).
    ///
    /// Tasks made after the listing was asked for may be missing from it, so they're kept: the Downloads screen
    /// asks for a listing as it opens, and a download started straight away was wiped from the queued list by the
    /// listing that came back after it (step 7 simulator test; AmritBani has the same code).
    ///
    /// Bytes received are kept only for the tasks still queued, and a running task's count so far comes with the
    /// listing, so the row's line is right as soon as the app opens again (phone test T13).
    func refreshQueued() {
        let asked = Set(bulkTasks.keys)
        background.getAllTasks { [weak self] tasks in
            let live = tasks.filter { $0.state == .running || $0.state == .suspended }.compactMap { t in
                BackgroundDownloads.parse(t.taskDescription).map {
                    (id: t.taskIdentifier, file: $0.file, bytes: $0.bytes, received: Int(t.countOfBytesReceived))
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.bulkTasks = self.bulkTasks.filter { !asked.contains($0.key) }
                for t in live where !self.bulkDone.contains(t.id) { self.bulkTasks[t.id] = (t.file, t.bytes) }
                let listed = Dictionary(live.map { ($0.id, $0.received) }, uniquingKeysWith: max)
                self.received = DownloadProgress.merge(self.received, listed, running: Set(self.bulkTasks.keys))
                self.listedOnce = true
                self.publishQueued()
            }
        }
    }

    private func publishQueued() {
        let files = Set(bulkTasks.values.map(\.file)).union(starting.keys)
        if files != queued { queued = files }
        queuedBytes = bulkTasks.values.reduce(0) { $0 + $1.bytes } + starting.values.reduce(0) { $0 + $1.bytes }
        // A request ends when none of its files is downloading: its book landed, or what was left failed.
        if listedOnce {
            let live = requests.filter { !$0.value.isDisjoint(with: files) }
            if live.count != requests.count {
                requests = live
                shown = shown.filter { live[$0.key] != nil }
            }
        }
    }

    /// What `voice`'s row shows as downloaded while its book downloads: its files on the phone and the bytes
    /// received so far for the rest, never less than the row showed last in this download (DownloadProgress).
    func bytesDownloaded(voice: String, files: [AudioFile]) -> Int {
        let stored = Set(files.filter { localURL(for: $0) != nil }.map(\.file))
        let bytes = DownloadProgress.bytes(book: files, stored: stored, tasks: bulkTasks.mapValues(\.file),
                                           received: received, shown: shown[voice] ?? 0)
        shown[voice] = bytes
        return bytes
    }

    /// Bytes received so far by the tasks running, from the session's queue. Only tasks still queued are kept: a
    /// stopped task can report once more before its cancel reaches the session (DownloadProgress.merge).
    fileprivate func receiving(_ snapshot: [Int: Int]) {
        let next = DownloadProgress.merge(received, snapshot, running: Set(bulkTasks.keys))
        if next != received { received = next }
    }

    /// A task's bytes received stop counting: it landed, ended or was stopped.
    private func forget(_ tasks: some Sequence<Int>) {
        var next = received
        tasks.forEach { next[$0] = nil }
        if next.count != received.count { received = next }
    }

    /// A voice's whole book is downloading because that voice asked for it: the row says Downloading and offers
    /// Stop only then, not because another voice queued a file the two share (voices review, finding 1).
    func isDownloading(_ voice: String) -> Bool {
        !(requests[voice] ?? []).isDisjoint(with: queued)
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
        let task = URLSession.shared.downloadTask(with: url) { [weak self] temporary, response, error in
            // The temporary file is deleted when this returns, so move it here.
            var landed = false
            if let temporary, error == nil, (response as? HTTPURLResponse)?.statusCode == 200,
               Self.isWhole(temporary, bytes: file.bytes, sha1: file.sha1) {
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

    /// Whether a downloaded file is the catalog's copy: its size, and its sha1 when the catalog gives one (voices
    /// review, finding 5). Called off the main thread: hashing a chapter takes a moment.
    nonisolated static func isWhole(_ url: URL, bytes: Int, sha1: String?) -> Bool {
        guard let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, size == bytes else { return false }
        guard let sha1 else { return true }
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return false }
        return Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha1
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

    /// Queue `voice`'s whole book (`files`) in the background session, which carries on with the phone locked:
    /// every file not on the phone and not already queued. The tasks are made off the main thread (AmritBani
    /// downloads review, finding 3). A file the play-ahead downloader is fetching is handed over to the background
    /// session, so moving to another chapter can't leave the book a chapter short (voices review, finding 6).
    func downloadAll(_ files: [AudioFile], voice: String, baseURL: String) {
        let book = Set(files.map(\.file))
        let todo = files.filter { localURL(for: $0) == nil && !queued.contains($0.file) }
            .compactMap { f in f.url(base: baseURL).map { (url: $0, description: BackgroundDownloads.describe(f), file: f.file, bytes: f.bytes) } }
        guard !todo.isEmpty || !book.isDisjoint(with: queued) else { return }
        requests[voice, default: []].formUnion(book)
        shown[voice] = nil
        let handedOver = Set(todo.map(\.file))
        waiting.removeAll { handedOver.contains($0.file.file) }
        if let active, handedOver.contains(active) { task?.cancel() }     // its completion starts the next one
        downloading = Set(waiting.map(\.file.file) + (active.map { [$0] } ?? []))
        guard !todo.isEmpty else { return }
        batches += 1
        let batch = batches
        todo.forEach { starting[$0.file] = ($0.bytes, batch) }
        publishQueued()
        let session = background!
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let made = todo.map { item -> (task: URLSessionDownloadTask, file: String, bytes: Int) in
                let task = session.downloadTask(with: item.url)
                task.taskDescription = item.description
                task.resume()
                return (task, item.file, item.bytes)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                for m in made {
                    let id = m.task.taskIdentifier
                    // Stopped while its task was being made: Stop's listing may have come before the task did, so
                    // it's cancelled here (download progress review, finding 4).
                    guard self.starting[m.file]?.batch == batch else {
                        m.task.cancel()
                        self.bulkDone.insert(id)
                        continue
                    }
                    self.starting[m.file] = nil
                    if !self.bulkDone.contains(id) { self.bulkTasks[id] = (m.file, m.bytes) }
                }
                self.publishQueued()
            }
        }
    }

    /// Stop `voice`'s download: cancel the files it asked for that no other voice's request needs.
    func stop(voice: String) {
        let files = SharedDownloads.toStop(voice, requests: requests)
        requests[voice] = nil
        shown[voice] = nil
        stopAll(files)
    }

    /// Stop queued downloads of these files. A file that lands afterward is dropped, and a task still being made
    /// is cancelled once it is (downloadAll).
    private func stopAll(_ ids: Set<String>) {
        let stopping = bulkTasks.filter { ids.contains($0.value.file) }.keys
        for task in stopping {
            bulkDone.insert(task)
            bulkTasks[task] = nil
        }
        forget(stopping)
        ids.forEach { starting[$0] = nil }
        publishQueued()
        background.getAllTasks { [weak self] tasks in
            let stop = tasks.filter { BackgroundDownloads.parse($0.taskDescription).map { ids.contains($0.file) } ?? false }
            stop.forEach { $0.cancel() }
            let stopped = Set(stop.map(\.taskIdentifier))
            DispatchQueue.main.async { self?.bulkDone.formUnion(stopped) }
        }
    }

    /// Remove `voice`'s book: delete `files`, the ones of it no other voice needs (SharedDownloads.toRemove).
    func remove(voice: String, files: Set<String>) {
        requests[voice] = nil
        shown[voice] = nil
        stopAll(files)
        files.forEach {
            try? FileManager.default.removeItem(at: root.appendingPathComponent($0))
            localKnown[$0] = false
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
            // And the folders that leaves empty, such as a dropped voice's (voices review, finding 10).
            PlaybackLogic.emptyFolders(in: root).forEach { try? FileManager.default.removeItem(at: $0) }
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
                self.forget(stopped)
                self.publishQueued()
            }
        }
    }

    /// Space the phone can give to downloads the listener asked for.
    static var freeBytes: Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    /// A background download finished. The delegate checked it and set it aside (`staged`, nil when it wasn't the
    /// catalog's copy): put it in place when it's still wanted. Runs on the main queue.
    fileprivate func landed(task: Int, file: String, staged: URL?) {
        forget([task])                  // from now on it counts from the phone, or not at all
        guard !bulkDone.contains(task) else {               // stopped or removed since
            if let staged { try? FileManager.default.removeItem(at: staged) }
            return
        }
        bulkDone.insert(task)
        bulkTasks[task] = nil
        publishQueued()
        guard let staged else { return }
        guard Self.place(staged, at: root.appendingPathComponent(file)) else {
            try? FileManager.default.removeItem(at: staged)
            return
        }
        localKnown[file] = nil          // checked again on disk next time
        changes += 1
    }

    fileprivate func ended(task: Int) {
        bulkDone.insert(task)
        forget([task])
        if bulkTasks.removeValue(forKey: task) != nil { publishQueued() }
    }

    /// Bytes stored for these files.
    func bytesStored(_ files: [AudioFile]) -> Int {
        files.filter { localURL(for: $0) != nil }.reduce(0) { $0 + $1.bytes }
    }
}

/// The background session's delegate (spec 4.2). The session calls it on its own queue: a landed file is checked
/// there (size and sha1) and moved aside before its temporary copy goes, then handed to the store on the main
/// queue, in the order the session reported. A task carries its size, sha1 and file in its description, so a
/// download started before the app closed can still be checked and put in place.
nonisolated final class BackgroundDownloads: NSObject, URLSessionDownloadDelegate {
    /// iOS's completion for the session's events when it woke the app for them (AppDelegate).
    @MainActor static var finishEvents: (() -> Void)?
    /// The session reported its events before iOS handed over the completion: call it when it comes (AmritBani
    /// downloads review, finding 6).
    @MainActor static var eventsFinishedEarly = false
    private weak let store: DownloadStore?
    /// Bytes received so far by each task running, and when they were last sent to the store (phone test T13).
    /// Touched only on the session's queue, which runs one call at a time, so the lock is never waited on.
    private let written = OSAllocatedUnfairLock(initialState: Written())

    nonisolated private struct Written: Sendable {
        var bytes: [Int: Int] = [:]
        var sentAt: ContinuousClock.Instant?
    }

    init(store: DownloadStore) {
        self.store = store
    }

    /// "bytes sha1 file", with "-" for a catalog without sha1s.
    static func describe(_ f: AudioFile) -> String { "\(f.bytes) \(f.sha1 ?? "-") \(f.file)" }

    /// A task's description; also reads "bytes file", from a build before sha1s.
    static func parse(_ description: String?) -> (bytes: Int, sha1: String?, file: String)? {
        let parts = (description ?? "").split(separator: " ").map(String.init)
        guard (2...3).contains(parts.count), let bytes = Int(parts[0]), let file = parts.last, !file.isEmpty else { return nil }
        let sha1 = parts.count == 3 && parts[1] != "-" ? parts[1] : nil
        return (bytes, sha1, file)
    }

    /// A task received more: kept here, and handed to the store at most four times a second, so the Downloads
    /// screen isn't redrawn for every packet. The store hears in the session's order, so a task's bytes never
    /// arrive after its file has landed.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let id = downloadTask.taskIdentifier
        let now = ContinuousClock.now
        let snapshot: [Int: Int]? = written.withLock { w in
            w.bytes[id] = Int(totalBytesWritten)
            if let sent = w.sentAt, now - sent < .milliseconds(250) { return nil }
            w.sentAt = now
            return w.bytes
        }
        guard let snapshot else { return }
        let store = store
        DispatchQueue.main.async { MainActor.assumeIsolated { store?.receiving(snapshot) } }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let id = downloadTask.taskIdentifier
        written.withLock { $0.bytes[id] = nil }         // the file counts from the phone now, or not at all
        guard let d = Self.parse(downloadTask.taskDescription) else { return }
        var staged: URL?
        if (downloadTask.response as? HTTPURLResponse)?.statusCode == 200, DownloadStore.isWhole(location, bytes: d.bytes, sha1: d.sha1) {
            let aside = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            if (try? FileManager.default.moveItem(at: location, to: aside)) != nil { staged = aside }
        }
        let store = store
        let file = d.file
        let ready = staged
        DispatchQueue.main.async { MainActor.assumeIsolated { store?.landed(task: id, file: file, staged: ready) } }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let id = task.taskIdentifier
        written.withLock { $0.bytes[id] = nil }         // finished, failed or stopped
        let store = store
        DispatchQueue.main.async { MainActor.assumeIsolated { store?.ended(task: id) } }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let finish = Self.finishEvents {
                    finish()
                    Self.finishEvents = nil
                } else {
                    Self.eventsFinishedEarly = true
                }
            }
        }
    }
}
