import AVFoundation
import Foundation

/// Family voices (#694, docs/family-voice-spec.md): a family's own recordings of chapters, kept on the phone with the
/// timing the phone works out for each (F1 to F3). The rules are FamilyVoiceLogic's; this keeps the files.
///
/// - Where: Application Support/FamilyVoices, apart from downloaded recordings (Application Support/Audio), so no
///   clean-up of downloads touches them. Unlike downloads they stay in iCloud backup: they can't be downloaded again.
///   index.json lists voices, recordings and the next numbers; each recording has its own numbered folder with the
///   recording, named for sharing ("Mataji, Chapter XI.m4a"), and its timing.json once timed.
/// - A recording is saved the moment it's finished or chosen, before its timing (AmritBani review, finding 2). Until
///   it's timed it plays without the highlight. A timing cut off by the app closing, stopped by the sheet closing, or
///   failed is tried again at the next launch.
/// - The index is written before the list in memory changes, and before any file is deleted (AmritBani review,
///   finding 5). A numbered folder already on the phone is never written over.
/// - Timing can be stopped, and says how far it has got (`progress`; AmritBani review, finding 6).
@Observable
final class FamilyVoiceStore {
    private(set) var index = FamilyIndex()
    /// The family voices as voices the player reads, after the catalog's (F6).
    private(set) var voices: [Voice] = []
    /// How far each timing under way has got, 0 to 1, by recording number.
    private(set) var progress: [Int: Double] = [:]
    /// Whether this phone can time a recording (FamilyTranscriber.isOffered): iOS 26 or later with SpeechTranscriber
    /// and its en-US model. Without it, Add a family voice and Help's entry don't show. Recordings already made still
    /// play.
    private(set) var isOffered = false

    /// Called when a recording's timing is done, so the player lights a chapter it has loaded.
    @ObservationIgnored var onTimed: ((FamilyRecording) -> Void)?
    @ObservationIgnored private var tasks: [Int: Task<FamilyRecording, Error>] = [:]
    @ObservationIgnored private var timingCache: [Int: [TimingEntry]] = [:]
    @ObservationIgnored private let root: URL

    /// Whether the index on the phone has been read (family voices review, S2).
    private enum IndexState {
        /// Read, or there's none and no recording: the store can write.
        case ready
        /// It's there but couldn't be read yet (as before the phone's first unlock, when iOS may start the app early):
        /// nothing is written over it, and it's read again at launch (reopen).
        case locked
        /// It couldn't be decoded (set aside, never written over) or it's gone while recordings are on the phone: at
        /// launch the recordings' folders are read back into it (reopen).
        case lost
    }
    @ObservationIgnored private var state = IndexState.ready

    /// The next voice number is kept here too, outside the index, so a lost index can't make an old number name
    /// someone else.
    private static let nextVoiceKey = "familyNextVoice"

    /// Application Support/FamilyVoices.
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FamilyVoices", isDirectory: true)
    }

    private var indexURL: URL { root.appendingPathComponent("index.json") }

    init() {
        root = Self.folder
        load()
    }

    /// Reads the index. One there but unreadable locks the store; one that can't be decoded is set aside, and one gone
    /// while recordings are on the phone leaves them to be read back at launch (reopen).
    private func load() {
        let fm = FileManager.default
        var loaded = FamilyIndex()
        state = .ready
        if fm.fileExists(atPath: indexURL.path) {
            guard let data = try? Data(contentsOf: indexURL) else {
                state = .locked
                return
            }
            if let decoded = try? JSONDecoder().decode(FamilyIndex.self, from: data) {
                loaded = decoded
            } else {
                let aside = root.appendingPathComponent("index-unreadable-\(Int(Date().timeIntervalSince1970)).json")
                try? fm.moveItem(at: indexURL, to: aside)
                state = .lost
            }
        } else if !folders().isEmpty {
            state = .lost
        }
        // A recording whose file has gone (it can't be played) isn't listed.
        loaded.recordings = loaded.recordings.filter { fm.fileExists(atPath: root.appendingPathComponent($0.file).path) }
        loaded.nextVoice = max(loaded.nextVoice, UserDefaults.standard.integer(forKey: Self.nextVoiceKey))
        apply(FamilyVoiceLogic.settled(FamilyVoiceLogic.atLaunch(loaded), folders: folders()))
    }

    /// At launch, once the book is loaded: an index that couldn't be read is read again, and recordings whose index was
    /// lost are read back from their folders, named by their files, so none stays unlisted (family voices review, S2).
    func reopen(chapters: [ChapterSummary]) async {
        if state == .locked { load() }
        guard state == .lost else { return }
        let lines = Dictionary(chapters.map { ($0.key, $0.chapterLine) }, uniquingKeysWith: { first, _ in first })
        let listed = Set(index.recordings.map(\.number))
        let root = root
        let numbers = folders().subtracting(listed)
        let found = (try? await Self.detached { numbers.compactMap { Self.found($0, in: root) } }) ?? []
        let next = FamilyVoiceLogic.recovered(found, into: index, lines: lines)
        guard (try? write(next)) != nil else { return }
        apply(next)
        state = .ready
    }

    /// What a numbered folder holds: its recording, and its timing when it was timed.
    nonisolated private static func found(_ number: Int, in root: URL) -> FamilyVoiceLogic.Found? {
        let fm = FileManager.default
        let folder = root.appendingPathComponent("\(number)", isDirectory: true)
        guard let name = (try? fm.contentsOfDirectory(atPath: folder.path))?.first(where: { $0.hasSuffix(".m4a") }) else { return nil }
        let file = folder.appendingPathComponent(name)
        guard let audio = try? AVAudioFile(forReading: file) else { return nil }
        let attributes = try? fm.attributesOfItem(atPath: file.path)
        var f = FamilyVoiceLogic.Found(number: number, fileName: name, seconds: Double(audio.length) / audio.processingFormat.sampleRate,
                                       bytes: attributes?[.size] as? Int ?? 0,
                                       added: attributes?[.creationDate] as? Date ?? Date())
        if let timing = try? DataFile.decode(ChapterTimings.self, at: folder.appendingPathComponent("timing.json")) {
            let summary = FamilyVoiceLogic.summary(timing.entries)
            f.timedChapter = timing.chapter
            f.lit = summary.lit
            f.total = summary.total
        }
        return f
    }

    /// The numbered folders on the phone.
    private func folders() -> Set<Int> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return Set(names.compactMap(Int.init))
    }

    // MARK: What the screens and the player ask for

    var recordings: [FamilyRecording] { index.recordings }

    /// Each family voice with a recording, in the order added: the Who is reading? names.
    var names: [FamilyVoiceName] {
        index.voices.filter { v in index.recordings.contains { $0.voice == v.number } }
    }

    func recording(_ number: Int) -> FamilyRecording? { index.recordings.first { $0.number == number } }

    func name(of r: FamilyRecording) -> String { index.voices.first { $0.number == r.voice }?.name ?? "" }

    /// The recording this person already has of this chapter, which a new one replaces (the screen asks first).
    func recording(named name: String, chapter: String) -> FamilyRecording? {
        FamilyVoiceLogic.recording(named: name, chapter: chapter, in: index)
    }

    /// The voice's name as first given, for a name typed in any capitals; the typed name for a new voice.
    func displayName(_ typed: String) -> String {
        FamilyVoiceLogic.voice(named: typed, in: index)?.name ?? FamilyVoiceLogic.cleanName(typed)
    }

    /// A recording's file on the phone.
    func url(of r: FamilyRecording) -> URL { root.appendingPathComponent(r.file) }

    /// A family file ("family:3/Mataji, Chapter XI.m4a") on the phone, or nil when it isn't there or isn't a family
    /// file. A family recording plays only from the phone, never from the server (AmritBani review, finding 4).
    func url(forFile file: String) -> URL? {
        guard let path = FamilyVoiceLogic.path(ofFile: file) else { return nil }
        let url = root.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// A family voice's timing of a chapter: empty until it's timed with a unit lit, so it plays without the
    /// highlight.
    func timings(voice: String, key: String) -> [TimingEntry] {
        guard let number = FamilyVoiceLogic.number(ofVoice: voice),
              let r = index.recordings.first(where: { $0.voice == number && $0.chapter == key }), r.isTimed else { return [] }
        if let cached = timingCache[r.number] { return cached }
        let entries = (try? DataFile.decode(ChapterTimings.self, at: root.appendingPathComponent(r.timingFile)))?.entries ?? []
        timingCache[r.number] = entries
        return entries
    }

    /// Checks once, at launch, whether this phone can time a recording.
    func checkOffered() async {
        #if DEBUG
        // Test aid: "-SVFamilyTranscript" stands in for the recognizer, so the Simulator, which has no SpeechTranscriber,
        // offers family voices (FamilyVoiceDebug).
        if FamilyVoiceDebug.transcript != nil {
            isOffered = true
            return
        }
        #endif
        isOffered = await FamilyTranscriber.isOffered()
    }

    // MARK: Adding and removing

    /// Saves a finished or chosen recording (a file in the temporary folder, AAC mono at 64 kbps) as this person's
    /// recording of the chapter, before its timing. A recording this voice had of the chapter is replaced: its timing
    /// stops and its files go, after the index no longer lists it. The caller stops the player first if it holds that
    /// recording (AmritBani review, finding 4).
    func add(audio: URL, name: String, chapter: String, chapterLine: String) throws -> FamilyRecording {
        guard state == .ready else { throw CocoaError(.fileWriteNoPermission) }
        let fm = FileManager.default
        let file = try AVAudioFile(forReading: audio)
        let seconds = Double(file.length) / file.processingFormat.sampleRate
        let bytes = (try? fm.attributesOfItem(atPath: audio.path)[.size] as? Int) ?? 0
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        guard let plan = FamilyVoiceLogic.adding(index, name: name, chapter: chapter, chapterLine: chapterLine, seconds: seconds,
                                                 bytes: bytes, added: Date(), taken: folders()) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let folder = root.appendingPathComponent(plan.recording.folder, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)       // a new folder, never one already there
        do {
            try fm.moveItem(at: audio, to: url(of: plan.recording))
            try write(plan.index)
        } catch {
            // Nothing listed it yet: the file goes back where it was, and the empty folder goes.
            try? fm.moveItem(at: url(of: plan.recording), to: audio)
            try? fm.removeItem(at: folder)
            throw error
        }
        apply(plan.index)
        for old in plan.replaced { deleteFiles(old) }
        return plan.recording
    }

    /// Removes a recording: the index first, then its files. Its timing stops if it's under way. The caller stops
    /// the player first if it holds it (AmritBani review, finding 4).
    func remove(_ number: Int) {
        guard state == .ready, let r = recording(number), let next = FamilyVoiceLogic.removing(index, recording: number) else { return }
        guard (try? write(next)) != nil else { return }
        apply(next)
        deleteFiles(r)
    }

    private func deleteFiles(_ r: FamilyRecording) {
        tasks[r.number]?.cancel()
        tasks[r.number] = nil
        progress[r.number] = nil
        timingCache[r.number] = nil
        try? FileManager.default.removeItem(at: root.appendingPathComponent(r.folder, isDirectory: true))
    }

    private func write(_ index: FamilyIndex) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try encoder.encode(index).write(to: indexURL, options: .atomic)
        let kept = UserDefaults.standard.integer(forKey: Self.nextVoiceKey)
        if index.nextVoice > kept { UserDefaults.standard.set(index.nextVoice, forKey: Self.nextVoiceKey) }
    }

    private func apply(_ next: FamilyIndex) {
        index = next
        let v = FamilyVoiceLogic.voices(next)
        if v != voices { voices = v }
    }

    // MARK: Timing (F1, F3)

    /// Starts timing a saved recording, or returns the timing already under way. Nil when it can't be timed now (gone,
    /// or timed already). The task's value is the timed recording; it throws CancellationError when stopped
    /// (`stopTiming`), and the recording is saved again, to be timed at the next launch.
    @discardableResult
    func startTiming(_ number: Int, data: DataService) -> Task<FamilyRecording, Error>? {
        if let task = tasks[number] { return task }
        guard state == .ready, let r = recording(number), let units = data.chapter(key: r.chapter)?.units,
              let started = FamilyVoiceLogic.startTiming(index, recording: number), (try? write(started)) != nil else { return nil }
        apply(started)
        progress[number] = 0
        let audio = url(of: r)
        let report: @Sendable (Double) -> Void = { share in
            Task { @MainActor in self.report(number, share) }
        }
        let task = Task { () throws -> FamilyRecording in
            defer {
                tasks[number] = nil
                progress[number] = nil
            }
            do {
                let heard = try await Self.hear(audio, progress: report)
                let entries = try await Self.detached { try FamilyTiming.time(units: units, heard: heard) }
                try Task.checkCancellation()
                return try finish(number, chapter: r.chapter, entries: entries)
            } catch {
                // Stopped, whatever the recognizer threw as it was stopped (review, nit 1): saved again, not failed.
                let stopped = error is CancellationError || Task.isCancelled
                let next = stopped ? FamilyVoiceLogic.stopTiming(index, recording: number) : FamilyVoiceLogic.failTiming(index, recording: number)
                if let next, (try? write(next)) != nil { apply(next) }
                throw error
            }
        }
        tasks[number] = task
        return task
    }

    /// How far a timing under way has got. A late report after it ended changes nothing, and the bar never goes back.
    private func report(_ number: Int, _ share: Double) {
        guard let now = progress[number] else { return }
        progress[number] = max(now, min(1, share))
    }

    /// Stops a timing under way: the recording stays, saved, to be timed at the next launch.
    func stopTiming(_ number: Int) {
        tasks[number]?.cancel()
    }

    /// At launch: times every recording saved or failed, one at a time, oldest first. Only where the phone can.
    func timePending(data: DataService) async {
        guard isOffered else { return }
        for r in FamilyVoiceLogic.toTime(index) {
            _ = try? await startTiming(r.number, data: data)?.value
        }
    }

    /// Keeps a finished timing: the timing file beside the recording, then the index. A recording removed or replaced
    /// meanwhile keeps nothing.
    private func finish(_ number: Int, chapter: String, entries: [TimingEntry]) throws -> FamilyRecording {
        let (lit, total) = FamilyVoiceLogic.summary(entries)
        guard let next = FamilyVoiceLogic.finishTiming(index, recording: number, lit: lit, total: total),
              let r = next.recordings.first(where: { $0.number == number }) else { throw CancellationError() }
        try JSONEncoder().encode(ChapterTimings(chapter: chapter, entries: entries))
            .write(to: root.appendingPathComponent(r.timingFile), options: .atomic)
        try write(next)
        timingCache[number] = nil
        apply(next)
        progress[number] = 1
        onTimed?(r)
        return r
    }

    /// The recording's words with their times: the recognizer's on the phone, or in a debug build the transcript
    /// "-SVFamilyTranscript" names (FamilyVoiceDebug).
    private static func hear(_ audio: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [FamilyTiming.HeardWord] {
        #if DEBUG
        if let transcript = FamilyVoiceDebug.transcript {
            return try await FamilyVoiceDebug.heard(transcript, progress: progress)
        }
        #endif
        let runs = try await FamilyTranscriber.runs(of: audio, progress: progress)
        return FamilyTiming.heard(runs: runs)
    }

    /// Work off the main thread, stopped when the task awaiting it is.
    nonisolated static func detached<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        let job = Task.detached(priority: .userInitiated) { try work() }
        return try await withTaskCancellationHandler { try await job.value } onCancel: { job.cancel() }
    }

    // MARK: Bringing a recording in (F4)

    /// A chosen recording, copied into a temporary file as AAC, mono, 64 kbps (F3), in whatever format iOS's own audio
    /// engine opens (F4): m4a, mp3, wav, aac, caf. Stereo is mixed to mono with both channels (AmritBani review,
    /// finding 12). Throws when it can't be opened; a file cut off part way is deleted. AmritBani's importAudio, with
    /// `progress` (the share brought in, 0 to 1), so the bar moves while a long file comes in (AmritBani review,
    /// finding 6).
    nonisolated static func importAudio(from source: URL, progress: @Sendable (Double) -> Void = { _ in }) throws -> URL {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let input = try AVAudioFile(forReading: source)
        guard input.length > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        var finished = false
        defer { if !finished { try? FileManager.default.removeItem(at: target) } }
        // The output file is closed (and its AAC finished) when convert returns, before it's handed over.
        func convert() throws {
            let output = try AVAudioFile(forWriting: target, settings: recordingSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
            guard let converter = AVAudioConverter(from: input.processingFormat, to: output.processingFormat) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            converter.downmix = true
            let chunk: AVAudioFrameCount = 1 << 16
            var ended = false
            while !ended {
                try Task.checkCancellation()
                guard let inBuffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: chunk) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                // Reading past the end throws (end of file, -39) rather than returning nothing, so stop at the length.
                let left = input.length - input.framePosition
                if left > 0 { try input.read(into: inBuffer, frameCount: AVAudioFrameCount(min(Int64(chunk), left))) }
                if inBuffer.frameLength == 0 { ended = true }
                let capacity = AVAudioFrameCount(Double(inBuffer.frameLength) * output.processingFormat.sampleRate
                                                 / input.processingFormat.sampleRate) + 4096
                guard let outBuffer = AVAudioPCMBuffer(pcmFormat: output.processingFormat, frameCapacity: capacity) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                var given = false
                var error: NSError?
                let status = converter.convert(to: outBuffer, error: &error) { _, inputStatus in
                    if ended {
                        inputStatus.pointee = .endOfStream
                        return nil
                    }
                    if given {
                        inputStatus.pointee = .noDataNow
                        return nil
                    }
                    given = true
                    inputStatus.pointee = .haveData
                    return inBuffer
                }
                if let error { throw error }
                if status == .error { throw CocoaError(.fileReadCorruptFile) }
                if outBuffer.frameLength > 0 { try output.write(from: outBuffer) }
                progress(Double(input.framePosition) / Double(input.length))
            }
        }
        try convert()
        finished = true
        return target
    }

    /// AAC, mono, 64 kbps: about 30 MB an hour (F3). The recorder uses the same.
    nonisolated static var recordingSettings: [String: Any] {
        [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000]
    }
}
