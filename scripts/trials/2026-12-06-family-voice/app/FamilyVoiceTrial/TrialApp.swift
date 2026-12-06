// Trial (#694, Dec 6, 2026): can an iPhone time a family member's reading the way the Mac pipeline does?
// A throwaway app, not part of ShirdiVani.
//
// On launch it transcribes the bundled chapter (Avani Pandya's chapter XI copy, 11.m4a) with Apple's
// on-device SpeechAnalyzer and SpeechTranscriber, en-US, with word times, exactly as
// scripts/tools/transcribe.swift does on the Mac. It writes two files to its Documents folder:
//   11.txt       the transcript, in transcribe.swift's format (compare.py reads it)
//   11-run.json  the speech model check or download, the transcription's wall time, the audio's length,
//                the device and its iOS version
// It never asks for speech recognition permission itself: the run JSON records the permission state
// before and after, so the run shows whether SpeechAnalyzer needs it. The Info.plist has the usage
// description, so a prompt the system shows can't crash the app.
import AVFoundation
import Speech
import SwiftUI
import UIKit

@main
struct TrialApp: App {
    @State private var trial = Trial()

    var body: some Scene {
        WindowGroup {
            Text(trial.status)
                .font(.title3)
                .multilineTextAlignment(.center)
                .padding()
                .task { await trial.run() }
        }
    }
}

@MainActor
@Observable
final class Trial {
    var status = "Starting…"

    private static let chapter = "11"
    private static let localeID = "en-US"

    /// The Mac tool's transcriber, option for option.
    nonisolated static func makeTranscriber(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                          attributeOptions: [.audioTimeRange, .transcriptionConfidence])
    }

    func run() async {
        // A locked screen would suspend the app partway through.
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        let docs = URL.documentsDirectory
        let runURL = docs.appending(path: "\(Self.chapter)-run.json")
        let textURL = docs.appending(path: "\(Self.chapter).txt")
        try? FileManager.default.removeItem(at: runURL)      // the run JSON appears only when this run ends
        try? FileManager.default.removeItem(at: textURL)

        var report: [String: Any] = ["started": Self.timestamp(), "device": Self.device()]
        report["speech_authorization_before"] = Self.name(SFSpeechRecognizer.authorizationStatus())
        report["transcriber_is_available"] = SpeechTranscriber.isAvailable
        let locale = Locale(identifier: Self.localeID)          // as transcribe.swift: no locale lookup
        report["locale"] = locale.identifier
        report["supported_locale_equivalent"] = await SpeechTranscriber.supportedLocale(equivalentTo: locale)?.identifier ?? NSNull()
        report["installed_locales_before"] = await SpeechTranscriber.installedLocales.map(\.identifier).sorted()

        // 1. The speech model: installed already, or downloaded now.
        status = "Checking the speech model…"
        let clock = ContinuousClock()
        let assetStart = clock.now
        report["asset_status_before"] = "\(await AssetInventory.status(forModules: [Self.makeTranscriber(locale)]))"
        let freeBefore = Self.freeBytes()
        do {
            let progress = try await installModel(locale)
            report["asset_downloaded"] = progress != nil
            report["asset_progress"] = progress ?? NSNull()
        } catch {
            report["asset_error"] = "\(error)"
            // Not in transcribe.swift: if iOS wants the locale reserved first, reserve it and try once more.
            do {
                report["asset_reserved"] = try await AssetInventory.reserve(locale: locale)
                let progress = try await installModel(locale)
                report["asset_downloaded"] = progress != nil
                report["asset_progress"] = progress ?? NSNull()
            } catch {
                report["asset_retry_error"] = "\(error)"
            }
        }
        report["asset_seconds"] = Self.seconds(clock.now - assetStart)
        report["free_bytes_before_asset"] = freeBefore
        report["free_bytes_after_asset"] = Self.freeBytes()
        report["asset_status_after"] = "\(await AssetInventory.status(forModules: [Self.makeTranscriber(locale)]))"
        report["installed_locales_after"] = await SpeechTranscriber.installedLocales.map(\.identifier).sorted()

        // 2. The transcript, as transcribe.swift makes it with TIMINGS=1.
        status = "Transcribing…"
        do {
            guard let url = Bundle.main.url(forResource: Self.chapter, withExtension: "m4a") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let file = try AVAudioFile(forReading: url)
            let audioSeconds = Double(file.length) / file.fileFormat.sampleRate
            report["audio_file"] = url.lastPathComponent
            report["audio_seconds"] = audioSeconds
            report["audio_sample_rate"] = file.fileFormat.sampleRate
            report["audio_channels"] = file.fileFormat.channelCount

            let start = clock.now
            let t = Self.makeTranscriber(locale)
            let analyzer = SpeechAnalyzer(modules: [t])
            async let collected: [String] = t.results.reduce(into: []) { acc, r in
                var line = String(r.text.characters)
                let runs = r.text.runs.compactMap { run -> String? in
                    guard let tr = run.audioTimeRange else { return nil }
                    let w = String(r.text[run.range].characters).trimmingCharacters(in: .whitespaces)
                    return w.isEmpty ? nil : String(format: "%@@%.2f-%.2f", w, tr.start.seconds, tr.end.seconds)
                }
                line += "\n   timings: " + runs.joined(separator: " ")
                acc.append(line)
                let heard = r.range.end.seconds
                await MainActor.run { [weak self] in
                    self?.status = "Transcribing… heard to \(Self.clockText(heard)) of \(Self.clockText(audioSeconds))"
                }
            }
            if let last = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            let parts = try await collected
            let wall = Self.seconds(clock.now - start)

            // transcribe.swift prints one line per file; print adds the newline.
            let text = "\(locale.identifier) \(url.lastPathComponent): \(parts.joined(separator: " "))\n"
            try text.write(to: textURL, atomically: true, encoding: .utf8)
            report["results"] = parts.count
            report["timed_words"] = parts.reduce(0) { $0 + $1.components(separatedBy: "@").count - 1 }
            report["transcription_seconds"] = wall
            report["transcription_to_audio"] = wall / audioSeconds
            status = String(format: "Done in %.0f s", wall)
        } catch {
            report["error"] = "\(error)"
            // Where the transcriber is missing (the Simulator), the analyzer's error names the audio format.
            status = SpeechTranscriber.isAvailable ? "Failed: \(error.localizedDescription)"
                : "Failed: SpeechTranscriber isn't available here (\(error.localizedDescription))"
        }
        report["speech_authorization_after"] = Self.name(SFSpeechRecognizer.authorizationStatus())
        report["finished"] = Self.timestamp()
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: runURL, options: .atomic)
        }
        print("trial: \(status)")
    }

    /// Downloads and installs the speech model when it isn't on the phone, as transcribe.swift does. Returns the
    /// download's progress counts (the only size the API gives), or nil when the model was installed already.
    private func installModel(_ locale: Locale) async throws -> [String: Any]? {
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [Self.makeTranscriber(locale)]) else {
            return nil
        }
        status = "Downloading the speech model…"
        let progress = request.progress
        let totalAtStart = progress.totalUnitCount
        let watcher = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.status = String(format: "Downloading the speech model… %.0f%%", 100 * progress.fractionCompleted)
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        defer { watcher.cancel() }
        try await request.downloadAndInstall()
        return ["total_units_at_start": totalAtStart, "total_units": progress.totalUnitCount,
                "completed_units": progress.completedUnitCount, "kind": progress.kind?.rawValue ?? NSNull(),
                "description": progress.localizedDescription as String,
                "additional": progress.localizedAdditionalDescription as String]
    }

    // MARK: - Small helpers

    private static func device() -> [String: Any] {
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let env = ProcessInfo.processInfo.environment
        var simulator = false
        #if targetEnvironment(simulator)
        simulator = true
        #endif
        return [
            "model_identifier": env["SIMULATOR_MODEL_IDENTIFIER"] ?? machine,
            "model": UIDevice.current.model,
            "system": UIDevice.current.systemName,
            "system_version": UIDevice.current.systemVersion,
            "os_build": ProcessInfo.processInfo.operatingSystemVersionString,
            "simulator": simulator,
            "processors": ProcessInfo.processInfo.activeProcessorCount,
            "memory_bytes": ProcessInfo.processInfo.physicalMemory,
            "low_power_mode": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "thermal_state": ProcessInfo.processInfo.thermalState.rawValue,
        ]
    }

    private static func name(_ s: SFSpeechRecognizerAuthorizationStatus) -> String {
        switch s {
        case .notDetermined: "notDetermined"
        case .denied: "denied"
        case .restricted: "restricted"
        case .authorized: "authorized"
        @unknown default: "unknown(\(s.rawValue))"
        }
    }

    private static func freeBytes() -> Int64 {
        let values = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? -1
    }

    private static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    nonisolated private static func clockText(_ s: Double) -> String {
        let t = Int(s.rounded(.down))
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    private static func timestamp() -> String {
        ISO8601DateFormatter().string(from: .now)
    }
}
