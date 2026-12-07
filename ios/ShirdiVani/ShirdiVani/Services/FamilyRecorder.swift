import AVFoundation
import Foundation
import UIKit

/// Family voices (#694, docs/family-voice-spec.md): records someone reading a chapter, as AAC, mono, 64 kbps (F3),
/// with Start, Pause, Resume and Finish. AmritBani's FamilyRecorder, with its review's fixes:
/// - The screen stays on while recording, since the reader reads from it (through ScreenAwake, so a reader's own hold
///   stays); recording goes on if the phone locks anyway.
/// - A call or Siri pauses it, and it doesn't resume by itself, so nothing is recorded that wasn't meant to be: Resume
///   carries on (finding 8).
/// - The player is paused first. The audio session is put back afterwards only when this recorder changed it, and
///   turned off only when nothing is playing (finding 3).
@Observable
final class FamilyRecorder {
    enum Phase: Equatable {
        case idle
        /// Start was tapped and the microphone is being asked for: a second tap does nothing (review, nit 2).
        case starting
        case recording
        case paused
        case finished(URL)
        /// The microphone is turned off for ShirdiVani.
        case denied
        /// It couldn't start. Start tries again.
        case failed
    }

    private(set) var phase: Phase = .idle
    /// Seconds recorded so far.
    private(set) var elapsed: Double = 0

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private weak var playback: PlaybackService?
    /// Whether this recorder set the audio session, so stopping undoes only what it did.
    @ObservationIgnored private var sessionChanged = false
    @ObservationIgnored private let awake = UUID()

    var isRecording: Bool { phase == .recording || phase == .paused }

    func start(playback: PlaybackService) async {
        guard phase == .idle || phase == .denied || phase == .failed else { return }
        phase = .starting
        // iOS asks once, with the spec's words (NSMicrophoneUsageDescription).
        guard await AVAudioApplication.requestRecordPermission() else {
            phase = .denied
            return
        }
        self.playback = playback
        if playback.isPlaying { playback.pause() }
        // The lock screen's and headphones' Play wait until the recording ends, so the chapter can't start under it
        // and play on aloud after Finish (review, nit 3).
        playback.recordingFamilyVoice = true
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            let session = AVAudioSession.sharedInstance()
            sessionChanged = true
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
            let r = try AVAudioRecorder(url: url, settings: FamilyVoiceStore.recordingSettings)
            guard r.record() else { throw CocoaError(.fileWriteUnknown) }
            recorder = r
            elapsed = 0
            phase = .recording
            ScreenAwake.set(true, for: awake)
            observer = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                                              queue: .main) { [weak self] note in
                let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
                MainActor.assumeIsolated {
                    if type == .began { self?.pause() }
                }
            }
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard let self, let recorder = self.recorder else { return }
                    if recorder.isRecording { self.elapsed = recorder.currentTime }
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            playback.recordingFamilyVoice = false
            restoreSession()
            phase = .failed
        }
    }

    func pause() {
        guard phase == .recording, let recorder else { return }
        recorder.pause()
        elapsed = recorder.currentTime
        phase = .paused
    }

    func resume() {
        guard phase == .paused, let recorder else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        if recorder.record() {
            phase = .recording
        } else {
            // It couldn't carry on: keep what was recorded rather than lose it.
            finish()
        }
    }

    /// Ends the recording and hands over its file.
    func finish() {
        guard isRecording, let recorder else { return }
        elapsed = recorder.currentTime
        let url = recorder.url
        recorder.stop()
        tearDown()
        phase = .finished(url)
    }

    #if DEBUG
    /// Test aid: the recording step as it looks while recording or paused, with no microphone ("-SVFamilyRecorder").
    func showForTests(_ phase: Phase, elapsed: Double) {
        self.phase = phase
        self.elapsed = elapsed
    }
    #endif

    /// Ready to Start again after a finished recording couldn't be saved (review, S6). Its file stays where it is.
    func reset() {
        guard case .finished = phase else { return }
        phase = .idle
        elapsed = 0
    }

    /// Stops and throws the recording away: only after "Delete this recording?" (AmritBani review, finding 2).
    func cancel() {
        if let recorder {
            recorder.stop()
            recorder.deleteRecording()
        }
        tearDown()
        phase = .idle
        elapsed = 0
    }

    private func tearDown() {
        playback?.recordingFamilyVoice = false
        ticker?.cancel()
        ticker = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        recorder = nil
        ScreenAwake.set(false, for: awake)
        restoreSession()
    }

    /// The player's own setting back; the session is turned off only when nothing is playing. Nothing at all when this
    /// never changed it (closed before Start).
    private func restoreSession() {
        guard sessionChanged else { return }
        sessionChanged = false
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        if playback?.isPlaying != true { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
    }
}
