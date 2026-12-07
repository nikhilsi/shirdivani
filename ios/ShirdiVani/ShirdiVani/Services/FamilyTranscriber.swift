import AVFoundation
import Foundation
import Speech

/// Family voices (#694, docs/family-voice-spec.md F1): hears a family recording with Apple's own recognizer on the
/// phone, SpeechAnalyzer with SpeechTranscriber, en-US, with each word's time, option for option as the Mac pipeline's
/// scripts/tools/transcribe.swift and the Dec 6 trial (scripts/trials/2026-12-06-family-voice). FamilyTiming then times
/// the chapter from its runs with the pipeline's rules.
///
/// On Nikhil's iPhone the trial heard 13 minutes in 10.9 s with no permission asked and no download. The Simulators
/// have no SpeechTranscriber, so this runs on devices only; a debug build's "-SVFamilyTranscript" stands in for it on
/// the Simulator (FamilyVoiceDebug).
nonisolated enum FamilyTranscriber {
    /// The pipeline's locale, as transcribe.swift takes it: no locale lookup.
    static let localeID = "en-US"

    /// Where family voices are offered: iOS 26 or later, SpeechTranscriber available on this phone, and its en-US model
    /// supported (installed, downloading or ready to download). Elsewhere Add a family voice doesn't show.
    static func isOffered() async -> Bool {
        guard #available(iOS 26, *) else { return false }
        guard SpeechTranscriber.isAvailable else { return false }
        return await AssetInventory.status(forModules: [makeTranscriber()]) != .unsupported
    }

    /// transcribe.swift's transcriber.
    @available(iOS 26, *)
    static func makeTranscriber() -> SpeechTranscriber {
        SpeechTranscriber(locale: Locale(identifier: localeID), transcriptionOptions: [], reportingOptions: [],
                          attributeOptions: [.audioTimeRange, .transcriptionConfidence])
    }

    /// The recognizer's runs for the recording, each word with its time: the input FamilyTiming takes. The en-US model
    /// is installed first through AssetInventory if it isn't on the phone. `progress` gets the share done, 0 to 1: the
    /// model's download (when there is one) to 0.2, then the audio heard so far to 0.95; the timing after is quick.
    /// Stops with CancellationError when its task is cancelled.
    static func runs(of audio: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [FamilyTiming.Run] {
        guard #available(iOS 26, *) else { throw CocoaError(.featureUnsupported) }
        var base = 0.0
        do {
            base = try await install(progress: progress) ? 0.2 : 0
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // As the trial did: if iOS wants the locale reserved first, reserve it and try once more (family voices
            // review, S5). Neither path has run on a phone yet: the trial's had the model.
            _ = try? await AssetInventory.reserve(locale: Locale(identifier: localeID))
            base = try await install(progress: progress) ? 0.2 : 0
        }
        try Task.checkCancellation()
        let file = try AVAudioFile(forReading: audio)
        let seconds = max(1, Double(file.length) / file.fileFormat.sampleRate)
        let transcriber = makeTranscriber()
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let start = base
        return try await withTaskCancellationHandler {
            async let collected: [FamilyTiming.Run] = transcriber.results.reduce(into: []) { runs, result in
                for run in result.text.runs {
                    guard let range = run.audioTimeRange else { continue }
                    runs.append(FamilyTiming.Run(text: String(result.text[run.range].characters),
                                                 start: range.start.seconds, end: range.end.seconds))
                }
                progress(start + (0.95 - start) * min(1, result.range.end.seconds / seconds))
            }
            if let last = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            let runs = try await collected
            try Task.checkCancellation()
            return runs
        } onCancel: {
            Task { await analyzer.cancelAndFinishNow() }
        }
    }

    /// Downloads and installs the en-US model when it isn't on the phone, its progress the bar's first fifth. Whether
    /// it had to.
    @available(iOS 26, *)
    private static func install(progress: @escaping @Sendable (Double) -> Void) async throws -> Bool {
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [makeTranscriber()]) else { return false }
        let share = request.progress
        let watcher = Task {
            while !Task.isCancelled {
                progress(0.2 * share.fractionCompleted)
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { watcher.cancel() }
        try await withTaskCancellationHandler { try await request.downloadAndInstall() } onCancel: { share.cancel() }
        return true
    }
}
