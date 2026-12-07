import SwiftUI
import UniformTypeIdentifiers

/// Family voices (#694, docs/family-voice-spec.md): add someone in the family reading a chapter as a voice. Who is
/// reading, then record with the chapter's text on screen or choose a recording, then the phone works out when each
/// sentence and word starts, then the new voice is chosen and plays. The words are the spec's, approved by Nikhil on
/// Dec 6, 2026. AmritBani's AddFamilyVoiceView, with its review's fixes:
/// - A finished or chosen recording is saved at once, before its timing (finding 2). Closing the sheet after that keeps
///   it: it plays without the highlight until it's timed, which is tried again at the next launch. Only a recording
///   still in progress can be thrown away, and the sheet asks first.
/// - Closing stops the timing; the bar shows how far it has got (finding 6). The screen stays on while it works
///   (finding 7).
/// - Replacing asks first, and stops the player if it holds the old recording (finding 4).
/// - The buttons stack at large text sizes, and the names already added say which is chosen (finding 13).
///
/// A timing that fails shows the few-sentences line with none followed: the recording is saved and plays without the
/// highlight, and its timing is tried again at the next launch. The spec has no other words for it.
struct AddFamilyVoiceView: View {
    let dataService: DataService
    let playback: PlaybackService
    let theme: AppTheme

    /// The chapter the sheet opened for, kept for as long as it's open. The chapter screen under it moves on with the
    /// player (Follow, or Next on the lock screen), and the player plays on through the name, Files and the timing; a
    /// recording was filed under the next chapter, timed against its text, and could replace that chapter's recording
    /// without asking (family voices review, finding B1).
    @State private var key: String

    init(key: String, dataService: DataService, playback: PlaybackService, theme: AppTheme) {
        _key = State(initialValue: key)
        self.dataService = dataService
        self.playback = playback
        self.theme = theme
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var textSize: CGFloat = 19

    enum Step: Equatable {
        case who
        case recording
        /// A chosen recording being brought in as AAC.
        case bringingIn
        /// The saved recording being timed.
        case timing(Int)
        /// Done: the voice is chosen. `lit` of `total` units light.
        case done(name: String, lit: Int, total: Int)
    }

    @State private var step: Step = .who
    @State private var name = ""
    @State private var recorder = FamilyRecorder()
    @State private var choosing = false
    @State private var confirmReplace: Source?
    @State private var confirmDelete = false
    @State private var cantOpen = false
    @State private var work: Task<Void, Never>?
    @State private var awake = UUID()
    /// The chapter's text to read from, worked out once (readingPieces).
    @State private var pieces: [ReadingPiece] = []
    /// How much of a chosen recording has been brought in. A chosen recording's bar gives its first quarter to that,
    /// the rest to the timing; a recording made here has only the timing.
    @State private var brought = BringingIn()

    enum Source: Identifiable {
        case record, choose
        var id: Self { self }
    }

    private var family: FamilyVoiceStore { playback.family }
    private var chapterLine: String { dataService.summary(key: key)?.chapterLine ?? "" }
    private var cleanName: String { FamilyVoiceLogic.cleanName(name) }

    /// What Files offers (F4): whatever iOS's own audio engine opens. WhatsApp's voice notes (Ogg Opus) aren't.
    private static let audioTypes: [UTType] = [.mpeg4Audio, .mp3, .wav, UTType("public.aac-audio"), UTType("com.apple.coreaudio-format")]
        .compactMap { $0 }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .who: who
                case .recording: recording
                case .bringingIn: working(progress: 0.25 * brought.share)
                // The store drops a timing's progress as it ends, a moment before Ready shows: full meanwhile.
                case .timing(let number):
                    let share = family.progress[number] ?? 1
                    working(progress: brought.chosen ? 0.25 + 0.75 * share : share)
                case .done(let name, let lit, let total): done(name: name, lit: lit, total: total)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(theme.backgroundColor)
            .screenTitle("Add a family voice", theme: theme)
            .toolbarBackground(theme.backgroundColor, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if recorder.isRecording { confirmDelete = true } else { close() }
                    } label: {
                        Image(systemName: "xmark")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("family.close")
                }
            }
        }
        .tint(theme.accentColor)
        .interactiveDismissDisabled(step != .who)
        .onChange(of: recorder.phase) {
            if case .finished(let url) = recorder.phase { save(url, recorded: true) }
        }
        .onDisappear {
            work?.cancel()
            if case .timing(let number) = step { family.stopTiming(number) }
            ScreenAwake.set(false, for: awake)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: Self.audioTypes) { result in
            if case .success(let url) = result { bringIn(url) }
        }
        .alert(Text("\(family.displayName(name)) already has a recording of \(chapterLine). Replace it?"),
               isPresented: Binding(get: { confirmReplace != nil }, set: { if !$0 { confirmReplace = nil } }),
               presenting: confirmReplace) { source in
            Button("Replace", role: .destructive) { go(source) }
            Button("Cancel", role: .cancel) {}
        }
        // An alert, so Keep recording always shows: iOS 27 shows a confirmation dialog from a bar button as a popover
        // without its cancel button (family voices review, nit 10).
        .alert("Delete this recording?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                recorder.cancel()
                close()
            }
            Button("Keep recording", role: .cancel) {}
        }
        #if DEBUG
        .onAppear {
            // Test aid: "-SVOpen familyRecord:<key>" opens at the recording step, for the sweeps.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-SVOpen"), i + 1 < args.count, args[i + 1].hasPrefix("familyRecord:") {
                step = .recording
                // "-SVFamilyRecorder recording|paused": as it looks then (FamilyVoiceDebug).
                switch FamilyVoiceDebug.recorderPhase {
                case "recording": recorder.showForTests(.recording, elapsed: 754)
                case "paused": recorder.showForTests(.paused, elapsed: 754)
                default: break
                }
            }
        }
        #endif
    }

    // MARK: Who is reading

    private var who: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Record someone in your family reading \(chapterLine), or choose a recording you already have. ShirdiVani highlights each sentence as they read it. The recording stays on this \(UIDevice.current.model) and in its iCloud backup.")
                    .foregroundStyle(theme.primaryTextColor)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Who is reading?")
                    .font(.headline)
                    .foregroundStyle(theme.primaryTextColor)
                    .accessibilityAddTraits(.isHeader)
                TextField("Name, like Mataji", text: $name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .foregroundStyle(theme.primaryTextColor)
                    .padding(12)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 10).fill(theme.cardBackgroundColor))
                    .accessibilityIdentifier("family.name")
                if !family.names.isEmpty {
                    // The family voices already added, to pick one rather than type it again.
                    NameChips(names: family.names.map(\.name), selected: cleanName, theme: theme) { name = $0 }
                }
                // Side by side up to the default text size, one under the other above it. AnyLayout keeps the buttons
                // themselves as the layout changes; ViewThatFits made new ones, and Apple's audit, raising the text size,
                // saw the first pair stop growing ("partially unsupported").
                buttonLayout(alignment: .leading) { recordButton; chooseButton }
                    .disabled(cleanName.isEmpty)
                if cantOpen {
                    Text("ShirdiVani can't open this recording. Try one from Voice Memos.")
                        .foregroundStyle(theme.primaryTextColor)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("family.cantOpen")
                        .onAppear {
                            // VoiceOver hears it as it appears (review, nit 5).
                            AccessibilityNotification.Announcement(String(localized: "ShirdiVani can't open this recording. Try one from Voice Memos.")).post()
                        }
                }
            }
            .padding(20)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    /// A row of buttons at the default text size and below, a column above it, where two buttons side by side
    /// don't fit an iPhone's width.
    private func buttonLayout<Content: View>(alignment: HorizontalAlignment, @ViewBuilder _ content: () -> Content) -> some View {
        let layout = typeSize > .large
            ? AnyLayout(VStackLayout(alignment: alignment, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout(content)
    }

    private var recordButton: some View {
        Button { ask(.record) } label: {
            Text("Record now").frame(minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .filledLabel(theme)
        .accessibilityIdentifier("family.record")
    }

    private var chooseButton: some View {
        Button { ask(.choose) } label: {
            Text("Choose a recording").frame(minHeight: 32)
        }
        .buttonStyle(.bordered)
        .borderedLabel(theme)
        .accessibilityIdentifier("family.choose")
    }

    /// Asks before replacing this person's recording of this chapter (F2), then goes on.
    private func ask(_ source: Source) {
        cantOpen = false
        if family.recording(named: name, chapter: key) != nil {
            confirmReplace = source
        } else {
            go(source)
        }
    }

    private func go(_ source: Source) {
        switch source {
        case .record:
            brought.chosen = false
            step = .recording
        case .choose:
            #if DEBUG
            // Test aid: "-SVFamilyFile <file>" stands in for Files, which a UI test can't drive (FamilyVoiceDebug).
            if let path = FamilyVoiceDebug.file {
                bringIn(URL(fileURLWithPath: path))
                return
            }
            #endif
            choosing = true
        }
    }

    // MARK: Recording, with the chapter's text to read from

    private var recording: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text("Tap Start, then read from the text below. Tap Finish at the end.")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryTextColor)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                        Text(verbatim: piece.text)
                            .font(.system(size: textSize, weight: piece.bold ? .semibold : .regular, design: .serif))
                            .foregroundStyle(theme.primaryTextColor)
                            .lineSpacing(textSize * 0.2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
            .onAppear { if pieces.isEmpty { pieces = readingPieces } }
            controls
                .padding(.vertical, 14)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .background(theme.cardBackgroundColor.ignoresSafeArea(edges: .bottom))
        }
    }

    /// The chapter's text to read from, a paragraph at a time, a long one in pieces of whole sentences so no text view
    /// grows too tall to draw (reader review finding 1). The title and headings in bold.
    private var readingPieces: [ReadingPiece] {
        guard let chapter = dataService.chapter(key: key) else { return [] }
        let budget = ReaderLogic.chunkBudget(fontSize: Double(textSize), width: 320)
        var pieces = [ReadingPiece(text: "\(chapter.chapterLine)\n\(chapter.title)", bold: true)]
        for block in ReaderLogic.blocks(chapter) where block.kind != .title {
            switch block.kind {
            case .summary, .closing:
                pieces.append(ReadingPiece(text: block.units.flatMap(\.parts).joined(separator: "\n"), bold: false))
            case .heading:
                pieces.append(ReadingPiece(text: block.units.map(\.text).joined(separator: " "), bold: true))
            default:
                for units in ReaderLogic.chunks(block.units, budget: budget) {
                    pieces.append(ReadingPiece(text: units.map(\.text).joined(separator: " "), bold: false))
                }
            }
        }
        return pieces
    }

    @ViewBuilder
    private var controls: some View {
        VStack(spacing: 10) {
            if recorder.phase == .denied {
                Text("ShirdiVani can't use the microphone. Turn it on in Settings, ShirdiVani.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(theme.primaryTextColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("family.micOff")
            }
            buttonLayout(alignment: .center) {
                clockText
                // The pair stacks at the accessibility sizes, where two side by side don't fit (review, S3).
                let pair = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                pair { recordingButtons }
            }
        }
        // VoiceOver hears the microphone line as it appears.
        .onChange(of: recorder.phase) { _, phase in
            if phase == .denied {
                AccessibilityNotification.Announcement(String(localized: "ShirdiVani can't use the microphone. Turn it on in Settings, ShirdiVani.")).post()
            }
        }
    }

    /// Its own view, so the clock's ticks redraw only the clock, not the chapter's text.
    private var clockText: some View {
        RecordingClock(recorder: recorder, theme: theme)
    }

    /// Start, then Pause and Finish, then Resume and Finish, each at least 44 points tall (review, S3).
    @ViewBuilder
    private var recordingButtons: some View {
        switch recorder.phase {
        case .recording:
            recordingButton("Pause", id: "family.pause", filled: false) { recorder.pause() }
            recordingButton("Finish", id: "family.finish", filled: true) { recorder.finish() }
        case .paused:
            recordingButton("Resume", id: "family.resume", filled: true) { recorder.resume() }
            recordingButton("Finish", id: "family.finish", filled: false) { recorder.finish() }
        default:
            recordingButton("Start", id: "family.start", filled: true) { Task { await recorder.start(playback: playback) } }
                .disabled(recorder.phase == .starting)
        }
    }

    @ViewBuilder
    private func recordingButton(_ title: LocalizedStringKey, id: String, filled: Bool, action: @escaping () -> Void) -> some View {
        let button = Button(action: action) { Text(title).frame(minWidth: 60, minHeight: 32) }
        if filled {
            button.buttonStyle(.borderedProminent).filledLabel(theme).accessibilityIdentifier(id)
        } else {
            button.buttonStyle(.bordered).borderedLabel(theme).accessibilityIdentifier(id)
        }
    }

    // MARK: Saving, then the timing

    /// A finished or chosen recording, saved at once as this person's recording of the chapter, then timed. The
    /// recording it replaces stops first if the player holds it (AmritBani review, finding 4).
    private func save(_ audio: URL, recorded: Bool) {
        if let old = family.recording(named: name, chapter: key) { playback.release(old) }
        do {
            let saved = try family.add(audio: audio, name: name, chapter: key, chapterLine: chapterLine)
            startTiming(saved.number)
        } catch {
            // Rare: a full phone. A chosen recording's copy goes; a recording stays in the temporary folder rather than be
            // deleted here, and the recorder is ready to Start again (review, S6). The spec has no words for a recording
            // that couldn't be saved, so the can't-open line says it didn't work.
            if recorded { recorder.reset() } else { try? FileManager.default.removeItem(at: audio) }
            cantOpen = true
            step = .who
        }
    }

    /// A chosen recording: brought in as AAC, mono, 64 kbps off the main thread (F3), then saved.
    private func bringIn(_ source: URL) {
        step = .bringingIn
        brought.chosen = true
        brought.share = 0
        let box = brought
        work = Task {
            do {
                let converted = try await FamilyVoiceStore.detached {
                    try FamilyVoiceStore.importAudio(from: source) { share in Task { @MainActor in box.share = max(box.share, share) } }
                }
                // Closed as it finished: nothing is saved (review, nit 1).
                guard !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: converted)
                    return
                }
                save(converted, recorded: false)
            } catch {
                // Closed while bringing it in: nothing was saved.
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                cantOpen = true
                step = .who
            }
        }
    }

    /// Times the saved recording. The screen stays on meanwhile, so a long timing isn't stopped by the phone locking
    /// (AmritBani review, finding 7). Closing stops it; the recording stays, to be timed at the next launch.
    private func startTiming(_ number: Int) {
        step = .timing(number)
        guard let task = family.startTiming(number, data: dataService) else {
            if let r = family.recording(number) { finished(r) }
            return
        }
        ScreenAwake.set(true, for: awake)
        work = Task {
            defer { ScreenAwake.set(false, for: awake) }
            do {
                let r = try await task.value
                // Closed as it finished: the recording is timed, but a voice closed on isn't chosen (review, nit 1).
                guard !Task.isCancelled else { return }
                finished(r)
            } catch {
                // Closed: the recording stays, saved, to be timed at the next launch.
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                if let r = family.recording(number) { finished(r) }
            }
        }
    }

    /// The flow ends with the recording saved: the new voice is chosen and plays like any other (spec, step 5). A timing
    /// that failed says none of the chapter's units were followed: it plays without the highlight, and is timed again
    /// at the next launch.
    private func finished(_ r: FamilyRecording) {
        playback.changeVoice(to: FamilyVoiceLogic.voiceID(r.voice))
        let lit = r.isTimed ? r.lit : 0
        let total = r.timing == .timed ? r.total : (dataService.chapter(key: key)?.units.count ?? 0)
        let name = family.name(of: r)
        step = .done(name: name, lit: lit, total: total)
        AccessibilityNotification.Announcement(line(name: name, lit: lit, total: total)).post()
    }

    // MARK: Working and done

    private func working(progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Getting the sentences ready. This can take a minute.")
                .foregroundStyle(theme.primaryTextColor)
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: progress)
                .tint(theme.accentColor)
                .accessibilityIdentifier("family.progress")
        }
        .padding(20)
        .frame(maxWidth: 600, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private func readyLine(_ name: String, _ lit: Int, _ total: Int) -> String {
        String(localized: "Ready. \(lit) of \(total) sentences will be highlighted as \(name) reads.")
    }

    private func fewLine(_ lit: Int, _ total: Int) -> String {
        String(localized: "ShirdiVani could follow \(lit) of \(total) sentences. The others won't be highlighted, but the whole recording plays.")
    }

    /// Most sentences followed: say how many. Fewer than half: say the rest stay plain but it all plays.
    private func line(name: String, lit: Int, total: Int) -> String {
        FamilyVoiceLogic.isFew(lit: lit, total: total) ? fewLine(lit, total) : readyLine(name, lit, total)
    }

    private func done(name: String, lit: Int, total: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(verbatim: line(name: name, lit: lit, total: total))
                    .foregroundStyle(theme.primaryTextColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("family.result")
                Button { dismiss() } label: {
                    Text("Done").frame(minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .filledLabel(theme)
                .accessibilityIdentifier("family.done")
            }
            .padding(20)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    /// Closing throws away only a recording still in progress, after asking (the caller). A saved one stays, and a
    /// timing under way stops, to be done at the next launch.
    private func close() {
        if case .timing(let number) = step { family.stopTiming(number) }
        work?.cancel()
        ScreenAwake.set(false, for: awake)
        dismiss()
    }
}

/// A chosen recording being brought in, shared with the work off the main thread without touching the view
/// (AmritBani's TimingProgress).
@Observable
private final class BringingIn {
    var chosen = false
    var share = 0.0
}

/// A piece of the chapter's text on the recording screen.
private struct ReadingPiece {
    let text: String
    let bold: Bool
}

/// The time recorded so far. Paused, it goes quiet, so it's plain the recording waits for Resume (AmritBani review,
/// finding 8).
private struct RecordingClock: View {
    let recorder: FamilyRecorder
    let theme: AppTheme

    var body: some View {
        if recorder.isRecording {
            Text(verbatim: clock(recorder.elapsed))
                .font(.title3.monospacedDigit())
                .foregroundStyle(recorder.phase == .paused ? theme.secondaryTextColor : theme.primaryTextColor)
        }
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// The family voices already added, as names to tap (AmritBani's NameChips).
private struct NameChips: View {
    let names: [String]
    let selected: String
    let theme: AppTheme
    let onPick: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(names, id: \.self) { n in
                    let on = n.compare(selected, options: .caseInsensitive) == .orderedSame
                    Button { onPick(n) } label: {
                        Text(verbatim: n)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .foregroundStyle(on ? theme.onAccentColor : theme.primaryTextColor)
                            .background(Capsule().fill(on ? theme.accentColor : theme.cardBackgroundColor))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("family.chip")
                }
            }
        }
    }
}
