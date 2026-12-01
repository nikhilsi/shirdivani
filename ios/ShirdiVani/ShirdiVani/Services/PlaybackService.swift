import AVFoundation
import MediaPlayer
import UIKit

/// Plays the book in one voice with its sentence timings (spec 3.3, 3.4, 5). Adapted from AmritBani's
/// PlaybackService, keeping the fixes its reviews found.
///
/// - A Play starts a playlist: the chapter chosen and every chapter after it, so a chapter plays into the next to
///   the end of the book. The AVQueuePlayer holds only the chapter playing and the next one, so the next is
///   buffered before this one ends. A chapter's timings load as it comes up.
/// - The unit being read follows the audio clock and goes to NowReading, which the reader highlights.
/// - The lock screen, Control Center and headphones show the chapter with the photograph of Baba, and can play,
///   pause, skip 15 seconds and scrub. Calls and Siri pause; it resumes only when iOS says it should.
/// - Seven speeds keep the voice's pitch, and the speed holds through a pause and a Play from the lock screen.
/// - While something is loaded the player owns the Continue place: chapter, unit and seconds, saved every few
///   seconds and on pause, an interruption and the app going to the background (spec 3.4).
/// - The first Play streams from R2 and keeps a copy of the chapter playing and the next (DownloadStore).
@Observable
final class PlaybackService {

    /// One chapter in the playlist, with its recording and its timings (filled in as it comes up).
    struct Item: Equatable {
        let key: String
        let chapterLine: String
        let title: String
        let file: AudioFile
        var entries: [TimingEntry]
    }

    private(set) var items: [Item] = []
    private(set) var index = 0
    var now: Item? { items.indices.contains(index) ? items[index] : nil }
    var entries: [TimingEntry] { now?.entries ?? [] }
    /// The voice loaded. Avani Pandya until the picker arrives (step 7).
    private(set) var voice: Voice?

    private(set) var isPlaying = false
    /// True once the player has waited 15 seconds for the stream: the bar says it's waiting for the internet
    /// (AmritBani breaker finding 6).
    private(set) var stalled = false
    @ObservationIgnored private var stallTask: Task<Void, Never>?
    private(set) var isWaiting = false {
        didSet {
            if isWaiting != oldValue { updateNowPlaying() }
            if isWaiting && !oldValue { startStallTimer() } else if !isWaiting { stallTask?.cancel(); stalled = false }
        }
    }
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    /// The unit lit now, or nil before the first one and on a unit whose timing failed its check (spec 4.3).
    private(set) var litUnit: String?
    /// A plain sentence when the recording can't play. The next Play tries again.
    private(set) var problem: String?

    var speed: Float {
        didSet {
            UserDefaults.standard.set(speed, forKey: "playbackSpeed")
            player.defaultRate = speed
            if isPlaying { player.rate = speed }
            updateNowPlaying()
        }
    }

    let downloads: DownloadStore
    private let data: DataService
    private let settings: AppSettings
    private let nowReading: NowReading

    private let player = AVQueuePlayer()
    @ObservationIgnored private var currentItem: AVPlayerItem?
    @ObservationIgnored private var queuedItem: AVPlayerItem?
    @ObservationIgnored private var baseURL = ""
    /// The book reached its end. Nothing is saved until something plays again.
    @ObservationIgnored private var finished = false
    @ObservationIgnored private var wasPlayingBeforeInterruption = false
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var itemObservation: NSKeyValueObservation?
    @ObservationIgnored private var itemObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var lastSaved = Date.distantPast

    init(data: DataService, settings: AppSettings, nowReading: NowReading, downloads: DownloadStore) {
        self.data = data
        self.settings = settings
        self.nowReading = nowReading
        self.downloads = downloads
        speed = PlaybackLogic.speed(saved: UserDefaults.standard.float(forKey: "playbackSpeed"))
        player.defaultRate = speed
        player.automaticallyWaitsToMinimizeStalling = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        observePlayer()
        observeSession()
        configureRemoteCommands()
    }

    // MARK: What the screens ask for

    /// The chapter has a recording in the voice.
    func canPlay(_ key: String) -> Bool {
        data.voices?.defaultVoiceEntry?.readings[key] != nil
    }

    /// Play on a chapter's bar: resume this chapter when it's loaded; else start it at the Continue place when the
    /// place is in this chapter, or at its top.
    func playChapter(_ key: String) {
        if now?.key == key {
            play()
            return
        }
        let place = settings.continuePlace.flatMap { $0.chapter == key ? $0 : nil }
        load(from: key, at: { entries in place.map { PlaybackLogic.resumeTime(place: $0, entries: entries) } ?? 0 })
    }

    /// The chapter from its top.
    func startOver(_ key: String) {
        load(from: key, at: { _ in 0 })
    }

    /// Tap a sentence (spec 3.3): play from it, or from the next lit unit.
    func play(chapter key: String, fromUnit unit: String) {
        if now?.key == key, let start = PlaybackLogic.startTime(fromUnit: unit, in: entries) {
            seek(to: start)
            if !isPlaying { play() }
            return
        }
        load(from: key, at: { entries in PlaybackLogic.startTime(fromUnit: unit, in: entries) ?? 0 })
    }

    // MARK: Loading

    /// Load the book from `key` to its end, start where `startAt` says in that chapter's timings, and play.
    private func load(from key: String, at startAt: ([TimingEntry]) -> Double) {
        guard let catalog = data.voices, let voice = catalog.defaultVoiceEntry, let index = data.index else { return }
        saveNow()
        let keys = PlaybackLogic.playlist(from: key, order: index.chapters.map(\.key), voice: voice)
        let newItems: [Item] = keys.compactMap { k in
            guard let file = voice.readings[k], let s = data.summary(key: k) else { return nil }
            return Item(key: k, chapterLine: s.chapterLine, title: s.title, file: file, entries: [])
        }
        guard !newItems.isEmpty else { return }
        self.voice = voice
        baseURL = catalog.baseUrl
        items = newItems
        self.index = 0
        finished = false
        fillEntries(0)
        guard makeItems(at: startAt(items[0].entries)) else { return }
        downloadAhead()
        updateRemoteCommands()
        updateNowPlaying()
        play()
    }

    private func fillEntries(_ i: Int) {
        guard items.indices.contains(i), items[i].entries.isEmpty, let voice else { return }
        items[i].entries = data.timings(voice: voice.id, key: items[i].key)
    }

    /// Fresh player items for the chapter playing (at `seconds`) and the next one. Also how a failed stream is
    /// retried: a failed AVPlayerItem can't play again.
    @discardableResult
    private func makeItems(at seconds: Double) -> Bool {
        fillEntries(index)
        guard let item = playerItem(for: items[index]) else {
            problem = String(localized: "This recording is missing from the app.")
            return false
        }
        problem = nil
        // After a queue runs out, AVQueuePlayer keeps its rate, so a new item would start by itself while the
        // screen shows Play (AmritBani re-review, finding 1). Play starts it.
        if !isPlaying { player.pause() }
        player.removeAllItems()
        player.insert(item, after: nil)
        currentItem = item
        queuedItem = nil
        observeItem(item)
        enqueueNext()
        duration = items[index].file.seconds
        setTime(max(0, seconds))
        if time > 0 {
            player.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
        return true
    }

    /// The copy on the phone when there is one, else the stream from R2.
    private func playerItem(for item: Item) -> AVPlayerItem? {
        guard let url = downloads.localURL(for: item.file) ?? item.file.url(base: baseURL) else { return nil }
        let playerItem = AVPlayerItem(url: url)
        playerItem.audioTimePitchAlgorithm = .timeDomain      // natural pitch at 0.25x to 2x (spec 3.3)
        return playerItem
    }

    private func enqueueNext() {
        guard index + 1 < items.count, let next = playerItem(for: items[index + 1]) else { return }
        player.insert(next, after: currentItem)
        queuedItem = next
    }

    /// Keep the chapter playing and the next one on the phone (spec 4.2), the one playing first.
    private func downloadAhead() {
        guard items.indices.contains(index) else { return }
        downloads.download(items[index..<min(items.count, index + 2)].map(\.file), baseURL: baseURL)
    }

    /// Move to another chapter in the playlist, from `seconds` into it.
    private func jump(to newIndex: Int, at seconds: Double = 0) {
        guard items.indices.contains(newIndex), newIndex != index else { return }
        saveNow()
        let wasPlaying = isPlaying
        index = newIndex
        finished = false
        guard makeItems(at: seconds) else { return }
        downloadAhead()
        updateRemoteCommands()
        updateNowPlaying()
        if wasPlaying { play() } else { saveNow() }
    }

    // MARK: Controls

    func play() {
        guard now != nil else { return }
        if problem != nil || player.currentItem?.status == .failed || player.currentItem == nil {
            guard !items.isEmpty, makeItems(at: time) else { return }
        }
        finished = false
        try? AVAudioSession.sharedInstance().setActive(true)
        player.defaultRate = speed      // play() starts at defaultRate, so the speed survives a pause
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        saveNow()
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func skip(_ seconds: Double) { seek(to: time + seconds) }

    /// The next sentence; at a chapter's last, the next chapter.
    func nextSentence() {
        if let start = PlaybackLogic.nextStart(after: time, in: entries) {
            seek(to: start)
        } else if index + 1 < items.count {
            jump(to: index + 1)
        }
    }

    /// Back to the start of this sentence, or the one before; at a chapter's first, the chapter before's last
    /// lit sentence when it's in the playlist, else the top.
    func previousSentence() {
        if let start = PlaybackLogic.previousStart(before: time, in: entries) {
            seek(to: start)
        } else if index > 0 {
            fillEntries(index - 1)
            jump(to: index - 1, at: items[index - 1].entries.last { $0.passed }?.start ?? 0)
        } else {
            seek(to: 0)
        }
    }

    func nextChapter() { if index + 1 < items.count { jump(to: index + 1) } }
    func previousChapter() { if index > 0 { jump(to: index - 1) } }

    func seek(to seconds: Double) {
        let target = max(0, duration > 0 ? min(seconds, duration) : seconds)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        setTime(target)
        updateNowPlaying()
    }

    /// Save the place now (also when the app goes to the background).
    func saveNow() {
        guard let now, !finished else { return }
        let first = data.chapter(key: now.key)?.units.first?.id
        guard let place = PlaybackLogic.place(chapter: now.key, time: time, entries: entries, firstUnit: first) else { return }
        if settings.continuePlace != place { settings.continuePlace = place }
        lastSaved = Date()
    }

    private func setTime(_ seconds: Double) {
        time = seconds
        let unit = PlaybackLogic.litUnit(at: seconds, in: entries)
        if unit != litUnit { litUnit = unit }
        let key = now?.key
        if nowReading.loadedChapter != key { nowReading.loadedChapter = key }
        if nowReading.chapter != key || nowReading.unit != unit {
            nowReading.chapter = key
            nowReading.unit = unit
        }
    }

    // MARK: Observing the player

    private func startStallTimer() {
        stallTask?.cancel()
        stallTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, let self, self.isWaiting else { return }
            self.stalled = true
        }
    }

    private func observePlayer() {
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { [weak self] t in
            MainActor.assumeIsolated { self?.tick(t.seconds) }
        }
        statusObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let waiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            Task { @MainActor [weak self] in self?.isWaiting = waiting }
        }
    }

    private func observeItem(_ item: AVPlayerItem) {
        // .initial too: an item queued behind another may have failed before it became the one playing.
        itemObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            let failed = item.status == .failed
            let seconds = item.duration.seconds
            Task { @MainActor [weak self] in
                guard let self else { return }
                if failed {
                    self.streamFailed()
                } else if seconds.isFinite, seconds > 0 {
                    self.duration = seconds
                    self.updateNowPlaying()
                }
            }
        }
        itemObservers.forEach(NotificationCenter.default.removeObserver)
        itemObservers = [
            NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.itemEnded() }
            },
            // The connection dropped mid-play.
            NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.streamFailed() }
            },
        ]
    }

    /// The recording couldn't load or the connection dropped. Stop the queue too, or AVQueuePlayer moves on and
    /// plays the next chapter behind the message (AmritBani step 6 review, finding 1). Play rebuilds it.
    private func streamFailed() {
        player.pause()
        player.removeAllItems()
        currentItem = nil
        queuedItem = nil
        isPlaying = false
        problem = String(localized: "The recording couldn't play. Check your internet connection. Then tap Play to try again.")
        saveNow()
        updateNowPlaying()
    }

    private func tick(_ seconds: Double) {
        // Only the clock of our own recording: between AVQueuePlayer moving on and the end notification, or
        // after a failure, the player's clock belongs to another item.
        guard seconds.isFinite, now != nil, !finished, let item = player.currentItem, item === currentItem else { return }
        setTime(seconds)
        if isPlaying, Date().timeIntervalSince(lastSaved) >= 5 { saveNow() }
    }

    /// A chapter ended. The queue player is already on the next one: catch up with it.
    private func itemEnded() {
        guard index + 1 < items.count, let next = queuedItem else {
            reachedEnd()
            return
        }
        index += 1
        fillEntries(index)
        let wasStream = (next.asset as? AVURLAsset)?.url.isFileURL == false
        if next.status == .failed || (wasStream && downloads.localURL(for: items[index].file) != nil) {
            // The next chapter failed while it waited, or its file has landed since it was queued (so it plays
            // offline): give it a fresh item (AmritBani step 6 review, finding 2).
            guard makeItems(at: 0) else { return }
            if isPlaying { play() }
        } else {
            currentItem = next
            queuedItem = nil
            observeItem(next)
            enqueueNext()
            duration = items[index].file.seconds
            setTime(0)
        }
        saveNow()
        downloadAhead()
        updateRemoteCommands()
        updateNowPlaying()
    }

    /// The book's last chapter ended. A finished book starts from the top next time, as a finished bani does
    /// in AmritBani.
    private func reachedEnd() {
        player.pause()      // the queue is empty, but AVQueuePlayer keeps its rate (AmritBani re-review, finding 1)
        isPlaying = false
        finished = true
        currentItem = nil
        queuedItem = nil
        settings.continuePlace = nil
        setTime(0)
        updateNowPlaying()
    }

    // MARK: Calls, Siri and headphones (spec 3.3)

    private func observeSession() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated {
                guard let self, let type else { return }
                switch type {
                case .began:
                    self.wasPlayingBeforeInterruption = self.isPlaying
                    self.isPlaying = false
                    self.saveNow()
                    self.updateNowPlaying()
                case .ended:
                    // Resume only when iOS says so, and only what was playing when the call came in.
                    if options.contains(.shouldResume) && self.wasPlayingBeforeInterruption { self.play() }
                    self.wasPlayingBeforeInterruption = false
                @unknown default:
                    break
                }
            }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
            MainActor.assumeIsolated {
                if reason == .oldDeviceUnavailable { self?.pause() }      // headphones out: stop, don't blare
            }
        }
    }

    // MARK: Lock screen and Control Center (spec 3.3, 5)

    private func configureRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.play() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.skip(-15) }; return .success }
        c.skipForwardCommand.preferredIntervals = [15]
        c.skipForwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.skip(15) }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
        // Next and previous track step between chapters, for headphones and CarPlay; the lock screen shows the
        // 15-second skips (AmritBani step 6 review, finding 8).
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.nextChapter() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previousChapter() }; return .success }
        updateRemoteCommands()
    }

    private func updateRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.nextTrackCommand.isEnabled = index + 1 < items.count
        c.previousTrackCommand.isEnabled = index > 0
    }

    /// The photograph of Baba (spec 3.1, 3.3).
    private static let artwork: MPMediaItemArtwork? = UIImage(named: "Baba").map { image in
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    /// The lock screen's title, voice, duration, position and rate. Set on every change of state, speed or
    /// buffering, so the elapsed time stays right: iOS moves the clock between updates by the rate, which is 0
    /// while paused or buffering.
    private func updateNowPlaying() {
        guard let now else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: "\(now.chapterLine) · \(now.title)",
            MPMediaItemPropertyArtist: voice?.name ?? "",
            MPMediaItemPropertyAlbumTitle: "Shri Sai Satcharitra",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying && !isWaiting ? Double(speed) : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(speed),
        ]
        if let artwork = Self.artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
