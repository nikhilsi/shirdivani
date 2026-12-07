#if DEBUG
import Foundation

/// Test aids for family voices (#694), in debug builds only. No Simulator has SpeechTranscriber, so these let the
/// Simulator run the whole path after the recognizer: bringing a recording in, saving it, timing it with the
/// pipeline's rules (FamilyTiming), playing it with the highlight, Settings' Family voices and Remove.
///
/// - "-SVFamilyTranscript <file>": a transcript in transcribe.swift's text format (data/raw/transcripts-copies, for
///   example avani/11.txt) stands in for what the recognizer heard, and family voices are offered.
/// - "-SVFamilyFile <file>": Choose a recording takes this file (for example data/raw/copies/avani/11.m4a) instead of
///   opening Files, which a UI test can't drive.
/// - "-SVFamilyAdd <name>:<chapter key>": at launch, brings in "-SVFamilyFile" as that person's recording of the
///   chapter, saves it and times it with "-SVFamilyTranscript", through the store's own path, and chooses the voice,
///   as the sheet's Ready does. It prints "SVTest family added: ..." when done.
/// - "-SVTestFlight YES": shows Send to Nikhil, for the sweeps.
/// - "-SVFamilySlow <seconds>": the stand-in transcript takes that long, so a test can close the sheet mid-timing.
/// - "-SVFamilyRecorder recording|paused": with "-SVOpen familyRecord:<key>", the recording step as it looks while
///   recording or paused, 12:34 in, for the sweeps (no Simulator test can use the microphone).
enum FamilyVoiceDebug {
    static var transcript: String? { value(after: "-SVFamilyTranscript") }
    static var file: String? { value(after: "-SVFamilyFile") }
    static var showsSendToNikhil: Bool { UserDefaults.standard.bool(forKey: "SVTestFlight") }
    static var recorderPhase: String? { value(after: "-SVFamilyRecorder") }
    nonisolated static var slowSeconds: Double { UserDefaults.standard.double(forKey: "SVFamilySlow") }

    private static func value(after flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// The transcript's heard words, as read_heard reads them, with a short pause in steps so the screen shows
    /// "Getting the sentences ready" with its bar, as on a phone.
    nonisolated static func heard(_ path: String, progress: @escaping @Sendable (Double) -> Void) async throws -> [FamilyTiming.HeardWord] {
        let step = slowSeconds > 0 ? slowSeconds / 8 : 0.15
        for n in 1...8 {
            try await Task.sleep(for: .seconds(step))
            progress(0.95 * Double(n) / 8)
        }
        return try await FamilyVoiceStore.detached {
            FamilyTiming.readHeard(try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8))
        }
    }

    /// "-SVFamilyAdd <name>:<key>", once the book has loaded.
    static func addIfAsked(family: FamilyVoiceStore, data: DataService, playback: PlaybackService) async {
        guard let asked = value(after: "-SVFamilyAdd"), let path = file else { return }
        let parts = asked.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let summary = data.summary(key: parts[1]) else { return }
        do {
            let audio = try await FamilyVoiceStore.detached { try FamilyVoiceStore.importAudio(from: URL(fileURLWithPath: path)) }
            let saved = try family.add(audio: audio, name: parts[0], chapter: parts[1], chapterLine: summary.chapterLine)
            let timed = try await family.startTiming(saved.number, data: data)?.value
            playback.changeVoice(to: FamilyVoiceLogic.voiceID(saved.voice))
            print("SVTest family added: recording \(saved.number), voice \(saved.voice), \(timed?.lit ?? -1) of \(timed?.total ?? -1) lit")
        } catch {
            print("SVTest family add failed: \(error)")
        }
    }
}
#endif
