import AVFoundation
import MediaPlayer
import Network
import UIKit

/// Plays the book in one voice with its sentence timings (spec 3.3, 3.4, 5). Adapted from AmritBani's
/// PlaybackService, keeping the fixes its reviews found.
///
/// - A Play starts a playlist: the chapter chosen and every chapter after it, so a chapter plays into the next to
///   the end of the book. A parayan's play runs to the end of today's readings and stops, and its last chapter
///   playing to the end marks the day done (spec 3.5). A random passage stops, paused, at the end of its paragraph
///   (spec 3.6). The AVQueuePlayer holds only the chapter playing and the next one, so the next is
///   buffered before this one ends. A chapter's timings load as it comes up.
/// - The unit being read follows the audio clock and goes to NowReading, which the reader highlights.
/// - The lock screen, Control Center and headphones show the chapter with the photograph of Baba, and can play,
///   pause, skip 15 seconds and scrub. Calls and Siri pause; it resumes only when iOS says it should.
/// - Seven speeds keep the voice's pitch, and the speed holds through a pause and a Play from the lock screen.
/// - While it plays, the player owns its place (Continue, a parayan's own place, or none for a random passage):
///   chapter, unit, seconds and voice, saved every few seconds and at the moment playing stops. A paused player
///   writes nothing, so the reader can move Continue meanwhile (spec 3.4; player review finding 1).
/// - Each chapter plays in the chosen voice, or the default voice where the chosen one lacks it (spec 3.3).
/// - The first Play streams from R2 and keeps a copy of the chapter playing and the next (DownloadStore).
/// - Family voices (#694, F6) are voices after the catalog's six (`catalog`): their recordings play from the phone
///   only, never from R2, and downloads skip them. One not yet timed plays without the highlight.
@Observable
final class PlaybackService {

    /// One chapter in the playlist, with its recording and its timings (filled in as it comes up).
    struct Item: Equatable {
        let key: String
        let chapterLine: String
        let title: String
        /// The voice this chapter plays in: the chosen one, or the default where the chosen one lacks it.
        let voice: Voice
        let file: AudioFile
        var entries: [TimingEntry]
    }

    private(set) var items: [Item] = []
    private(set) var index = 0
    var now: Item? { items.indices.contains(index) ? items[index] : nil }
    var entries: [TimingEntry] { now?.entries ?? [] }
    /// The voice of the chapter playing.
    var voice: Voice? { now?.voice }
    /// Which place this play writes to (spec 3.4).
    private(set) var placeTarget: PlaybackLogic.PlaceTarget = .continueReading
    /// Bumped when the listener moves the player to another chapter (Next, Previous, the lock screen), with the
    /// chapter it left, so that chapter's screen follows even with Follow off (AmritBani sets finding 5; player
    /// review finding 2).
    private(set) var jumps = 0
    private(set) var jumpedFrom: String?
    /// A short note about a tap that couldn't play, read out by VoiceOver, gone after 4 seconds.
    private(set) var note: String?
    @ObservationIgnored private var noteTask: Task<Void, Never>?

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
    let family: FamilyVoiceStore
    private let data: DataService
    private let settings: AppSettings
    private let nowReading: NowReading

    private let player = AVQueuePlayer()
    @ObservationIgnored private var currentItem: AVPlayerItem?
    @ObservationIgnored private var queuedItem: AVPlayerItem?
    @ObservationIgnored private var baseURL = ""
    /// The readings this play runs through: the book, or today's for a parayan (ParayanLogic.playOrder). Kept so a
    /// change of voice rebuilds the same playlist.
    @ObservationIgnored private var order: [String] = []
    /// The playlist reached its end (the book's, or a parayan's day). Nothing is saved until something plays again,
    /// and no chapter screen counts this play as its own (isLoaded; parayan review finding 1). Observed, so the
    /// screens see it.
    private(set) var finished = false
    /// A random passage reading its paragraph (spec 3.6; Nikhil, Dec 6): the play stops by itself at the paragraph's
    /// end, paused there. Pause and Play keep the stop, and so does a tap on one of the paragraph's sentences, before
    /// or after the stop: it reads from there to the paragraph's end again. Play after the stop, a seek, Next,
    /// Previous, another chapter or a tap outside the paragraph end it, and the play goes on as any play does.
    /// A parayan's day stops by ending its playlist (reachedEnd), which finishes the play; this stop leaves the play
    /// loaded and paused mid-chapter, so Play carries on.
    private struct Passage {
        var paragraph: PassageParagraph
        /// The play has reached the paragraph's end and rests there.
        var stopped = false
    }
    @ObservationIgnored private var passage: Passage? {
        didSet { setPassageBoundary() }
    }
    /// The player's own call at the paragraph's end, to the millisecond: the 0.1-second clock alone could let the
    /// next sentence's first sound out.
    @ObservationIgnored private var passageBoundary: Any?
    /// Whether the phone can reach the internet, as the system reports it (NWPathMonitor, as DownloadsView uses).
    /// Without it a random passage picks only chapters on the phone (parayan review finding 2).
    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    @ObservationIgnored private var online = true
    @ObservationIgnored private var wasPlayingBeforeInterruption = false
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var itemObservation: NSKeyValueObservation?
    @ObservationIgnored private var itemObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var lastSaved = Date.distantPast

    init(data: DataService, settings: AppSettings, nowReading: NowReading, downloads: DownloadStore, family: FamilyVoiceStore) {
        self.data = data
        self.settings = settings
        self.nowReading = nowReading
        self.downloads = downloads
        self.family = family
        speed = PlaybackLogic.speed(saved: UserDefaults.standard.float(forKey: "playbackSpeed"))
        player.defaultRate = speed
        player.automaticallyWaitsToMinimizeStalling = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        observePlayer()
        observeSession()
        configureRemoteCommands()
        #if DEBUG
        // Test aid: "-SVOffline YES" acts as if there were no internet, for the random passage (finding 2). The
        // monitor isn't started then: its first report would arrive after and say online.
        if UserDefaults.standard.bool(forKey: "SVOffline") { online = false; return }
        #endif
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            MainActor.assumeIsolated { self?.online = up }
        }
        pathMonitor.start(queue: .main)
    }

    // MARK: What the screens ask for

    /// The bundle's voices and then the family voices (F6), as one list for the voice picker, the fallback, Continue
    /// and the parayan. Nil in a text-only build.
    var catalog: VoiceCatalog? { data.voices?.adding(family.voices) }

    /// The voice chosen to read (settings), or the default. A family voice since removed falls back to the default.
    var chosenVoice: Voice? {
        guard let catalog else { return nil }
        return settings.voice.flatMap(catalog.voice) ?? catalog.defaultVoiceEntry
    }

    /// The voices to choose from, in the catalog's order and then the family voices, each with which chapters play in
    /// another voice (spec 3.3; the voice picker, step 7). A family voice reads only the chapters recorded, so it has
    /// no credit and no such line: the player says so under a chapter it lacks (fallbackNote).
    var voiceChoices: [VoiceChoice] {
        guard let catalog, let order = data.index?.chapters.map(\.key) else { return [] }
        return catalog.voices.map { v in
            guard !FamilyVoiceLogic.isFamilyVoice(v.id) else { return VoiceChoice(id: v.id, name: v.name, credit: "", fillIns: []) }
            return VoiceChoice(id: v.id, name: v.name, credit: v.credit ?? "",
                               fillIns: catalog.fillIns(for: v, order: order).map { PlaybackLogic.fillInLine(keys: $0.keys, reading: $0.voice.readingName) })
        }
    }

    /// More than one voice to choose from: the player offers Voice.
    var hasVoiceChoice: Bool { (catalog?.voices.count ?? 0) > 1 }

    /// Where a chapter looks for a recording: the chosen voice, the default, the backup (spec 3.3).
    private var voiceOrder: [Voice] { catalog?.fallbackOrder(chosen: chosenVoice) ?? [] }

    /// The chapter has a recording in the chosen voice, the default or the backup (spec 3.3).
    func canPlay(_ key: String) -> Bool {
        PlaybackLogic.canPlay(key, voices: voiceOrder)
    }

    /// The voice a chapter would play in now: the one loaded when it's loaded, else the first voice in the
    /// fallback order that reads it.
    func voiceName(for key: String) -> String {
        if now?.key == key, let voice { return voice.name }
        return playlistVoice(for: key)?.name ?? ""
    }

    /// Said under the player when a chapter plays in another voice than the one chosen, because the chosen
    /// voice's reading of it is incomplete (spec 3.3), for example "Chapter VI in Avani Pandya's reading".
    func fallbackNote(for key: String) -> String? {
        let playing = (now?.key == key ? voice : nil) ?? playlistVoice(for: key)
        guard let playing, let chosen = chosenVoice, playing.id != chosen.id,
              let line = data.summary(key: key)?.chapterLine else { return nil }
        return String(localized: "\(line) in \(playing.readingName)")
    }

    /// The play loaded is this chapter screen's own: on this chapter, not finished, and writing the place the
    /// screen's play would write (ParayanLogic.controlsLoadedPlay; parayan review finding 1). Only then do the
    /// screen's Play and its sentences control it; otherwise they start the screen's own play.
    func isLoaded(_ key: String, target: PlaybackLogic.PlaceTarget) -> Bool {
        ParayanLogic.controlsLoadedPlay(key: key, target: target, loadedKey: now?.key, loadedTarget: placeTarget,
                                        finished: finished, parayan: settings.parayan, book: bookOrder)
    }

    /// Play on a chapter's bar: resume this chapter when it's loaded as this screen's play (isLoaded); else start
    /// it at the screen's place when the place is in this chapter, or at its top.
    func playChapter(_ key: String, target: PlaybackLogic.PlaceTarget = .continueReading) {
        if isLoaded(key, target: target) {
            play()
            return
        }
        let place = settings.place(for: target).flatMap { $0.chapter == key ? $0 : nil }
        load(from: key, target: target, at: { item in
            place.map { PlaybackLogic.resumeTime(place: $0, entries: item.entries, voice: item.voice.id) } ?? 0
        })
    }

    /// The chapter from its top.
    func startOver(_ key: String, target: PlaybackLogic.PlaceTarget = .continueReading) {
        load(from: key, target: target, at: { _ in 0 })
    }

    /// Tap a sentence (spec 3.3): play from it, or from the next lit unit. A chapter with no timings can't play
    /// from a sentence: say so, rather than restart it from the top (player review finding 10).
    func play(chapter key: String, fromUnit unit: String, target: PlaybackLogic.PlaceTarget = .continueReading) {
        if isLoaded(key, target: target) {
            guard let start = PlaybackLogic.startTime(fromUnit: unit, in: entries) else {
                showNote(String(localized: "This sentence can't be played on its own."))
                return
            }
            // A tap inside a random passage's paragraph reads from there to its end again, before or after the stop;
            // a tap outside ends the stop (spec 3.6).
            passage = passage.map(\.paragraph).flatMap { p in
                ParayanLogic.tapKeepsPassage(p, key: key, unit: unit, start: start) ? Passage(paragraph: p) : nil
            }
            moveClock(to: start)
            if !isPlaying { play() }
            return
        }
        guard let voice = playlistVoice(for: key),
              PlaybackLogic.startTime(fromUnit: unit, in: data.timings(voice: voice.id, key: key)) != nil else {
            if canPlay(key) { showNote(String(localized: "This sentence can't be played on its own.")) }
            return
        }
        load(from: key, target: target, at: { item in PlaybackLogic.startTime(fromUnit: unit, in: item.entries) ?? 0 })
    }

    /// The voice changed (the picker, step 7). The whole playlist is rebuilt in the voice chosen now, around the
    /// chapter playing, so Previous plays the chapters before it in the new voice too (voices review, finding 3).
    /// AmritBani's replacePlaylist (voices review, finding 4):
    /// - The chapter playing keeps its recording (the new voice lacks it, or it's the same voice): it plays on
    ///   untouched, and the next chapter is queued again only when its recording changed and our item is still in
    ///   the player (after a failure or the end, Play rebuilds).
    /// - Otherwise it carries on in the new voice from the unit playing, playing or paused as it was (AmritBani
    ///   sets finding 4). The seconds of one voice mean nothing in another's recording, so the unit decides.
    /// - It downloads ahead only while playing, so trying voices while paused downloads nothing.
    func changeVoice(to id: String?) {
        settings.voice = id
        guard let now, let first = items.first else { return }
        var rebuilt = playlistItems(from: first.key, order: order)
        guard let i = rebuilt.firstIndex(where: { $0.key == now.key }) else { return }
        let wasPlaying = isPlaying
        if rebuilt[i].file == now.file {
            rebuilt[i].entries = now.entries
            let oldNext = items.indices.contains(index + 1) ? items[index + 1].file : nil
            let newNext = rebuilt.indices.contains(i + 1) ? rebuilt[i + 1].file : nil
            items = rebuilt
            index = i
            if newNext != oldNext, let currentItem, player.items().contains(currentItem) {
                if let queuedItem { player.remove(queuedItem) }
                queuedItem = nil
                enqueueNext()
            }
        } else {
            let unit = PlaybackLogic.playingUnit(at: time, in: entries)
            savePlace(on: .load)        // where the old voice was, if it was playing
            items = rebuilt
            index = i
            if finished { finished = false }
            restartStallTimer()
            fillEntries(i)
            var resume = unit.flatMap { PlaybackLogic.startTime(fromUnit: $0, in: items[i].entries) } ?? 0
            // A random passage keeps its paragraph, its stop now in the new voice's timings; stopped, it rests at the
            // new voice's end of the paragraph, so Play still carries on from the next one (spec 3.6). A unit playing
            // that's dark in the new voice would resume at the next lit one, which can be past the stop: it resumes
            // at the paragraph's end instead, and stops there (random passage review, nit 1).
            if let p = passage {
                let again = data.chapter(key: p.paragraph.key).flatMap {
                    ParayanLogic.passageParagraph(in: $0, of: p.paragraph.units[0], entries: items[i].entries)
                }
                passage = again.map { Passage(paragraph: $0, stopped: p.stopped) }
                if let again, p.stopped || resume >= again.stop { resume = again.rest }
            }
            guard makeItems(at: resume) else { return }
            if wasPlaying { play() }
        }
        if wasPlaying { downloadAhead() }
        updateRemoteCommands()
        updateNowPlaying()
    }

    /// What Random passage found: where it started playing, or why nothing played.
    enum PassageOutcome: Equatable {
        case started(PassageStart)
        /// No internet, and no chapter's recording is on the phone (finding 2).
        case nothingOnPhone
        /// Nothing can play (no recordings in this build).
        case nothing
    }

    /// A random passage (spec 3.6): a body paragraph picked at random, every one equally likely, whose first
    /// sentence is lit in the voice that would play its chapter and which is long enough to stand alone
    /// (ParayanLogic.passageStarts; finding 6). Without the internet it picks only among chapters on the phone
    /// (finding 2). It reads that paragraph and stops at its end, paused (`passage`; Nikhil, Dec 6). Play then carries
    /// on as any play does. It writes no place, then or after: Continue and the parayan's place stay put. The
    /// chapters and timings it reads are decoded off the main thread, the first time only (DataService.preload;
    /// finding 7).
    func playRandomPassage() async -> PassageOutcome {
        var isOnline = online
        #if DEBUG
        // Test aid: with "-SVBaseURL file:///...", the recordings are on this Mac, as reachable as the internet, so the
        // random passage picks from every chapter offline too (#719, test code review S7). "-SVOffline YES" still
        // acts as if there were no internet.
        if data.voices?.baseUrl.hasPrefix("file:") == true && !UserDefaults.standard.bool(forKey: "SVOffline") { isOnline = true }
        #endif
        let readings = ParayanLogic.passageReadings(bookOrder, online: isOnline) { key in
            guard let file = playlistVoice(for: key)?.readings[key] else { return false }
            return isOnPhone(file)
        }
        let pairs = readings.compactMap { key in playlistVoice(for: key).map { (key: key, voice: $0.id) } }
        if pairs.isEmpty { return isOnline || !hasRecordings ? .nothing : .nothingOnPhone }
        await data.preload(chapters: pairs.map(\.key), timings: pairs)
        var starts: [PassageStart] = []
        for pair in pairs {
            guard let chapter = data.chapter(key: pair.key) else { continue }
            starts += ParayanLogic.passageStarts(in: chapter, entries: data.timings(voice: pair.voice, key: pair.key))
                .map { PassageStart(key: pair.key, unit: $0) }
        }
        var pick = starts.randomElement()
        #if DEBUG
        // Test aid: "-SVSeed <n>" picks the same passage every time, for a UI test (#719).
        if UserDefaults.standard.object(forKey: "SVSeed") != nil {
            var generator = SeededGenerator(state: UInt64(truncatingIfNeeded: UserDefaults.standard.integer(forKey: "SVSeed")))
            pick = starts.randomElement(using: &generator)
        }
        #endif
        guard let pick else { return .nothing }
        play(chapter: pick.key, fromUnit: pick.unit, target: .nowhere)
        if isLoaded(pick.key, target: .nowhere), let chapter = data.chapter(key: pick.key) {
            passage = ParayanLogic.passageParagraph(in: chapter, of: pick.unit, entries: entries).map { Passage(paragraph: $0) }
        }
        #if DEBUG
        // Test aid: "-SVPassageNearEnd <seconds>" moves the passage that many seconds before its stop, keeping the
        // stop, so a UI test needn't wait through a long paragraph.
        if let p = passage?.paragraph, UserDefaults.standard.object(forKey: "SVPassageNearEnd") != nil {
            moveClock(to: max(time, p.stop - UserDefaults.standard.double(forKey: "SVPassageNearEnd")))
        }
        #endif
        return .started(pick)
    }

    /// A favorite's or search result's screen plays for no place too, so the player can't tell its taps from those on
    /// a random passage's screen. Its plays and taps call this first, so a passage's stop never carries over to it
    /// (random passage review, should-fix 3).
    func endPassageStop() {
        passage = nil
    }

    /// The build has recordings to play.
    private var hasRecordings: Bool { !voiceOrder.isEmpty }

    /// The parayan's day was marked read, or the parayan stopped. A play of it carries on to the end of its
    /// readings, but writes no place and finishes no day, so it can't put a place back into a day that's done.
    func detach(fromParayan id: String) {
        let detached = ParayanLogic.detached(placeTarget, from: id)
        if detached != placeTarget { placeTarget = detached }
    }

    #if DEBUG
    /// Test aid: the places, for a test's log.
    var placesForTests: String {
        let p = settings.parayan.map { "\($0.schedule.rawValue) day \($0.daysDone + 1), \($0.daysDone) done" } ?? "none"
        return "continue \(settings.continuePlace.map { "\($0.unit)@\(Int($0.seconds ?? -1))" } ?? "-"), "
            + "parayan places \(settings.parayanPlaces.values.map { "\($0.unit)@\(Int($0.seconds ?? -1))" }), parayan \(p), "
            + "target \(placeTarget)"
    }
    /// Test aid: whether the service thinks the internet is there, and which readings are on the phone.
    var offlineForTests: String {
        let onPhone = bookOrder.filter { key in playlistVoice(for: key)?.readings[key].map(isOnPhone) == true }
        return "online \(online), on the phone \(onPhone)"
    }
    /// Test aid: play silently, so a simulator test doesn't play out of the Mac's speakers.
    func muteForTests() { player.isMuted = true }
    /// Test aid: the playlist as "key:voice", the chapter playing marked with *, for a test's log.
    var playlistForTests: String {
        items.enumerated().prefix(index + 3).map { "\($0.element.key):\($0.element.voice.id)\($0.offset == index ? "*" : "")" }.joined(separator: " ")
    }
    /// Test aid: a random passage's paragraph and its stop, for a test's log.
    var passageForTests: String {
        guard let p = passage else { return "no passage" }
        return "passage \(p.paragraph.units.first ?? "-") to \(p.paragraph.units.last ?? "-"), stop \(p.paragraph.stop), "
            + "rest \(p.paragraph.rest)\(p.stopped ? ", stopped" : "")"
    }
    #endif

    /// The book's readings in order.
    private var bookOrder: [String] { data.index?.chapters.map(\.key) ?? [] }

    /// The recording is on the phone: downloaded, or a family recording (#694), which is only ever on the phone.
    private func isOnPhone(_ file: AudioFile) -> Bool {
        FamilyVoiceLogic.isFamilyFile(file.file) ? family.url(forFile: file.file) != nil : downloads.localURL(for: file) != nil
    }

    // MARK: Family voices (#694)

    /// The play holds this recording, playing it or queued (AmritBani review, finding 4): Remove and Replace stop it
    /// first, so the player never reads a deleted file.
    func holds(file: String) -> Bool {
        items.contains { $0.file.file == file }
    }

    /// Stops and unloads the play: its place is written first if it was playing, as a pause writes it. The chapter
    /// screens offer Play again, from that place.
    func stop() {
        savePlace(on: .pause)
        player.pause()
        player.removeAllItems()
        currentItem = nil
        queuedItem = nil
        passage = nil
        isPlaying = false
        problem = nil
        items = []
        index = 0
        order = []
        if finished { finished = false }
        duration = 0
        setTime(0)
        updateRemoteCommands()
        updateNowPlaying()
    }

    /// A family recording is about to be replaced or removed. The play stops if it holds it (AmritBani review,
    /// finding 4), writing its place first, and every place in that recording picks up by unit from now on, since its
    /// seconds meant a moment in the old recording (family voices review, S1).
    func release(_ r: FamilyRecording) {
        if holds(file: FamilyVoiceLogic.filePrefix + r.file) { stop() }
        settings.forgetSeconds(voice: FamilyVoiceLogic.voiceID(r.voice), chapter: r.chapter)
    }

    /// A family recording's timing is done: a chapter of it in the play lights from now on.
    func familyRecordingTimed(_ r: FamilyRecording) {
        let id = FamilyVoiceLogic.voiceID(r.voice)
        let held = items.indices.filter { items[$0].voice.id == id && items[$0].key == r.chapter }
        guard !held.isEmpty else { return }
        for i in held { items[i].entries = data.timings(voice: id, key: r.chapter) }
        setTime(time)
    }

    /// A family voice chosen and then removed with its last recording: the choice goes back to the default, so it
    /// can't linger in the settings.
    func forgetRemovedVoice() {
        if let id = settings.voice, FamilyVoiceLogic.isFamilyVoice(id), !family.voices.contains(where: { $0.id == id }) {
            settings.voice = nil
        }
    }

    private func playlistVoice(for key: String) -> Voice? {
        PlaybackLogic.voice(for: key, in: voiceOrder)
    }

    /// A short note above the player, read out by VoiceOver, gone after 4 seconds (as AmritBani's line note).
    private func showNote(_ text: String) {
        noteTask?.cancel()
        note = text
        AccessibilityNotification.Announcement(text).post()
        noteTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.note = nil
        }
    }

    // MARK: Loading

    /// The readings in `order` from `key` to its end, each chapter in the chosen voice, the default or the backup.
    private func playlistItems(from key: String, order: [String]) -> [Item] {
        PlaybackLogic.playlist(from: key, order: order, voices: voiceOrder).compactMap { e in
            guard let file = e.voice.readings[e.key], let s = data.summary(key: e.key) else { return nil }
            return Item(key: e.key, chapterLine: s.chapterLine, title: s.title, voice: e.voice, file: file, entries: [])
        }
    }

    /// Load the readings from `key` to the end of the book (for a parayan, to the end of today's readings), start
    /// where `startAt` says in the first chapter, and play. The place written from now on is `target`'s.
    private func load(from key: String, target asked: PlaybackLogic.PlaceTarget, at startAt: (Item) -> Double) {
        guard let catalog, !voiceOrder.isEmpty else { return }
        let (target, newOrder) = ParayanLogic.play(from: key, target: asked, parayan: settings.parayan, book: bookOrder)
        let newItems = playlistItems(from: key, order: newOrder)
        guard !newItems.isEmpty else { return }
        savePlace(on: .load)        // where the old play was, if it was playing
        baseURL = catalog.baseUrl
        order = newOrder
        items = newItems
        self.index = 0
        placeTarget = target
        passage = nil               // a new play; Random passage sets its own after this
        if finished { finished = false }
        restartStallTimer()
        fillEntries(0)
        guard makeItems(at: startAt(items[0])) else { return }
        downloadAhead()
        updateRemoteCommands()
        updateNowPlaying()
        play()
    }

    private func fillEntries(_ i: Int) {
        guard items.indices.contains(i), items[i].entries.isEmpty else { return }
        items[i].entries = data.timings(voice: items[i].voice.id, key: items[i].key)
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

    /// The copy on the phone when there is one, else the stream from R2. A family recording plays from the phone only:
    /// gone from it, it's missing.
    private func playerItem(for item: Item) -> AVPlayerItem? {
        let url = FamilyVoiceLogic.isFamilyFile(item.file.file)
            ? family.url(forFile: item.file.file)
            : downloads.localURL(for: item.file) ?? item.file.url(base: baseURL)
        guard let url else { return nil }
        let playerItem = AVPlayerItem(url: url)
        playerItem.audioTimePitchAlgorithm = .timeDomain      // natural pitch at 0.25x to 2x (spec 3.3)
        return playerItem
    }

    private func enqueueNext() {
        guard index + 1 < items.count, let next = playerItem(for: items[index + 1]) else { return }
        player.insert(next, after: currentItem)
        queuedItem = next
    }

    /// Keep the chapter playing and the next one on the phone (spec 4.2), the one playing first. A family recording is
    /// on the phone already and is never downloaded (F6).
    private func downloadAhead() {
        guard items.indices.contains(index) else { return }
        downloads.download(items[index..<min(items.count, index + 2)].map(\.file).filter { !FamilyVoiceLogic.isFamilyFile($0.file) },
                           baseURL: baseURL)
    }

    /// Move to another chapter in the playlist, from `seconds` into it.
    private func jump(to newIndex: Int, at seconds: Double = 0) {
        guard items.indices.contains(newIndex), newIndex != index else { return }
        savePlace(on: .jump)
        passage = nil               // the listener left the passage's chapter (spec 3.6)
        let wasPlaying = isPlaying
        jumpedFrom = now?.key
        index = newIndex
        if finished { finished = false }
        jumps += 1
        restartStallTimer()
        guard makeItems(at: seconds) else { return }
        downloadAhead()
        updateRemoteCommands()
        updateNowPlaying()
        if wasPlaying { play() }
    }

    // MARK: Controls

    /// A family voice is being recorded (FamilyRecorder): Play from the lock screen, Control Center or headphones does
    /// nothing until it ends, so the chapter can't start under the recording and play on aloud after Finish (family
    /// voices review, nit 3).
    @ObservationIgnored var recordingFamilyVoice = false

    func play() {
        guard now != nil, !recordingFamilyVoice else { return }
        // Play after a random passage stopped carries on from the next paragraph, as any play (spec 3.6).
        if passage?.stopped == true { passage = nil }
        if problem != nil || player.currentItem?.status == .failed || player.currentItem == nil {
            guard !items.isEmpty, makeItems(at: time) else { return }
        }
        if finished { finished = false }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.defaultRate = speed      // play() starts at defaultRate, so the speed survives a pause
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    /// Pause. The place is written at the moment playing stops; a pause when already paused writes nothing.
    func pause() {
        savePlace(on: .pause)
        player.pause()
        isPlaying = false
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

    /// The listener moves the play: the scrubber, the lock screen's skips, Next and Previous by sentence. It ends a
    /// random passage's stop, and the play goes on from there as any play does (spec 3.6).
    func seek(to seconds: Double) {
        passage = nil
        moveClock(to: seconds)
    }

    /// The player and the clock to `seconds` in the recording playing, touching nothing else.
    private func moveClock(to seconds: Double) {
        let target = max(0, duration > 0 ? min(seconds, duration) : seconds)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        setTime(target)
        updateNowPlaying()
    }

    /// Write the place for `event`, only while playing (PlaybackLogic.writesPlace; player review finding 1).
    /// ContentView calls this when the app leaves the screen.
    func savePlace(on event: PlaybackLogic.PlaceEvent) {
        guard PlaybackLogic.writesPlace(on: event, isPlaying: isPlaying) else { return }
        writePlace()
    }

    private func writePlace() {
        guard let now, !finished else { return }
        let first = data.chapter(key: now.key)?.units.first?.id
        guard let place = PlaybackLogic.place(chapter: now.key, time: time, entries: entries, firstUnit: first,
                                              voice: now.voice.id) else { return }
        settings.setPlace(place, for: placeTarget)
        lastSaved = Date()
    }

    /// Moves the clock and tells the reader what's read there. After the play has finished nothing is lit or
    /// playing until it plays again (PlaybackLogic.readingNow): Play from the lock screen rebuilds the item at 0
    /// before it clears `finished`, and the first tick after lights the unit.
    private func setTime(_ seconds: Double) {
        time = seconds
        let reading = PlaybackLogic.readingNow(at: seconds, in: entries, finished: finished)
        if reading.unit != litUnit { litUnit = reading.unit }
        let key = now?.key
        if nowReading.loadedChapter != key { nowReading.loadedChapter = key }
        if nowReading.chapter != key || nowReading.unit != reading.unit || nowReading.playing != reading.playing {
            nowReading.chapter = key
            nowReading.unit = reading.unit
            nowReading.playing = reading.playing
        }
        // The word being read (#716): published only when it changes, so the lit paragraph redraws per word.
        if nowReading.word != reading.word { nowReading.word = reading.word }
    }

    // MARK: Observing the player

    /// A new recording or a jump starts the 15 seconds again, so "Waiting for the internet." doesn't carry over
    /// from the last one (AmritBani breaker fix-review finding 4; player review finding 5).
    private func restartStallTimer() {
        stalled = false
        stallTask?.cancel()
        guard isWaiting else { return }
        startStallTimer()
    }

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
        savePlace(on: .streamFailed)       // where it stopped, if it was playing
        player.pause()
        player.removeAllItems()
        currentItem = nil
        queuedItem = nil
        isPlaying = false
        problem = String(localized: "The recording couldn't play. Check your internet connection. Then tap Play to try again.")
        updateNowPlaying()
    }

    private func tick(_ seconds: Double) {
        // Only the clock of our own recording: between AVQueuePlayer moving on and the end notification, or
        // after a failure, the player's clock belongs to another item.
        guard seconds.isFinite, now != nil, !finished, let item = player.currentItem, item === currentItem else { return }
        if let p = passage {
            // Stopped at a random passage's end, the clock rests there: a report past it is the player's own clock
            // from the moment it stopped, before the move back landed, and would light the next sentence.
            if p.stopped, seconds > p.paragraph.rest { return }
            // The boundary call is the stop; this catches one that didn't come.
            if !p.stopped, isPlaying, seconds >= p.paragraph.stop { reachPassageEnd(); return }
        }
        setTime(seconds)
        if Date().timeIntervalSince(lastSaved) >= 5 { savePlace(on: .tick) }
    }

    /// A chapter ended. The queue player is already on the next one: catch up with it. A random passage whose
    /// paragraph ran to the recording's end stops here instead (spec 3.6).
    private func itemEnded() {
        if passage?.stopped == false {
            reachPassageEnd()
            return
        }
        passage = nil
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
        savePlace(on: .chapterEnded)
        downloadAhead()
        updateRemoteCommands()
        updateNowPlaying()
    }

    /// The playlist's last chapter ended: the book's, or the last of a parayan's day. A finished book starts from
    /// the top next time, as a finished bani does in AmritBani. A parayan's day is done when that chapter is
    /// today's last, and the next day starts at its top (spec 3.5).
    private func reachedEnd() {
        player.pause()      // the queue is empty, but AVQueuePlayer keeps its rate (AmritBani re-review, finding 1)
        isPlaying = false
        finished = true
        // Only the parayan's own play, started from its screen, finishes a day (finding 3).
        if let p = settings.parayan, let key = now?.key {
            let ended = ParayanLogic.dayEnded(p, target: placeTarget, lastChapter: key,
                                              days: ParayanLogic.days(p.schedule, order: bookOrder))
            if ended.daysDone > p.daysDone {
                settings.parayan = ended
                // Say so: the screen otherwise just shows Play again (finding 4). VoiceOver reads the note out.
                showNote(String(localized: "Day \(ended.daysDone) is read."))
            }
        }
        currentItem = nil
        queuedItem = nil
        settings.setPlace(nil, for: placeTarget)
        setTime(0)
        updateNowPlaying()
    }

    /// The player calls at a random passage's stop while it's ahead, and at no other time.
    private func setPassageBoundary() {
        if let passageBoundary { player.removeTimeObserver(passageBoundary) }
        passageBoundary = nil
        guard let p = passage, !p.stopped else { return }
        let stop = NSValue(time: CMTime(seconds: p.paragraph.stop, preferredTimescale: 600))
        passageBoundary = player.addBoundaryTimeObserver(forTimes: [stop], queue: .main) { [weak self] in
            MainActor.assumeIsolated { self?.reachPassageEnd() }
        }
    }

    /// A random passage reached its paragraph's end (spec 3.6): paused there, as a pause leaves it, nothing torn
    /// down. The clock rests just before the stop, so the paragraph's last sentence stays lit and the page stays on
    /// it. If the recording ended first, the queue player has moved on to the next chapter: this one is loaded again,
    /// at its end.
    private func reachPassageEnd() {
        guard var p = passage, !p.stopped else { return }
        guard now?.key == p.paragraph.key else {
            passage = nil
            return
        }
        pause()
        p.stopped = true
        passage = p
        if player.currentItem !== currentItem {
            makeItems(at: p.paragraph.rest)
            updateNowPlaying()
        } else {
            moveClock(to: p.paragraph.rest)
        }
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
                    self.savePlace(on: .interruption)      // before isPlaying goes false: only if it was playing
                    self.isPlaying = false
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
                // Headphones out: stop, don't blare. Only when playing: a pause when already paused would write
                // the paused chapter's place over the reader's (player review finding 1).
                guard reason == .oldDeviceUnavailable, let self, self.isPlaying else { return }
                self.pause()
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

#if DEBUG
/// Test aid: the same numbers every time from a seed (SplitMix64), for "-SVSeed" (#719).
nonisolated struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
#endif
