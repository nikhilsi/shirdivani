import SwiftUI

/// The player at the bottom of a chapter (spec 3.3), adapted from AmritBani's PlayerBar: play and pause, the
/// previous and next sentence, the position, the speed, the voice, and the Follow switch that keeps the lit
/// sentence in view. Before this chapter is loaded it offers to continue from the saved place, or start over.
/// The lock screen keeps 15-second skips. Voice opens the voice picker (step 7).
struct PlayerBar: View {
    /// The Play button follows the text size, up to 64 pt (AmritBani breaker finding 8).
    @ScaledMetric(relativeTo: .title2) private var playSize: CGFloat = 48
    @Bindable var playback: PlaybackService
    let theme: AppTheme
    /// This chapter is the one loaded in the player.
    let isLoaded: Bool
    /// The chosen voice's name.
    let voice: String
    /// Said above Voice when this chapter plays in another voice, for example "Chapter VI in Avani Pandya's voice".
    let fallback: String?
    /// The saved sentence's first words, shown before playback starts when there's a place to continue from.
    let continueLine: String?
    let onPlay: () -> Void
    let onStartOver: () -> Void
    @Binding var follow: Bool
    /// Family voices (#694): whether the voice list ends with Add a family voice (the phone can time a recording), and
    /// the chapter's Add sheet, which opens once the list has closed. A binding, not a closure: the list's close handler
    /// is kept from when the list opened, which can be before the phone was found to offer it (it opened at launch in
    /// the first UI test run, and the add then did nothing).
    var offersFamilyVoice = false
    var addFamilyVoice: Binding<Bool>? = nil

    /// The slider's own value: it follows the clock while you're not touching it. A binding rebuilt with the bar
    /// ten times a second during play lost the drag (AmritBani phone test round 2).
    @State private var sliderValue: Double = 0
    @State private var dragging = false
    @State private var choosingVoice = false
    /// Add a family voice was tapped in the voice list: it opens once the list has closed.
    @State private var addAfterClose = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 8) {
            if let note = playback.note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(theme.primaryTextColor)
                    .multilineTextAlignment(.center)
            }
            if isLoaded, let problem = playback.problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(theme.primaryTextColor)
                    .multilineTextAlignment(.center)
            } else if isLoaded, playback.stalled {
                Text("Waiting for the internet.")
                    .font(.footnote)
                    .foregroundStyle(theme.primaryTextColor)
            }
            if isLoaded {
                position
            } else if let continueLine {
                // The line is whole at every size: it's already the sentence's first eight words
                // (ReaderLogic.firstWords), so it has no line limit. At the accessibility sizes Start over goes
                // under it, so the words keep the width (the sweep found it cut to one line, #719).
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text("Continue from: \(continueLine)")
                        .foregroundStyle(theme.secondaryTextColor)
                        .fixedSize(horizontal: false, vertical: true)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
                    Button(action: onStartOver) {
                        Text("Start over")
                            .frame(minWidth: 44, minHeight: 44)      // a full touch target (player review finding 8)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(theme.accentColor)
                    .accessibilityIdentifier("player.startOver")
                }
                .font(.footnote)
            }
            HStack {
                speedMenu
                Spacer(minLength: 8)
                Button { playback.previousSentence() } label: {
                    Image(systemName: "backward.end.fill").font(.title2)
                        .frame(minWidth: 44, minHeight: 44)     // a full-size tap area (the sweep found 25 by 21, #719)
                        .contentShape(Rectangle())
                }
                .disabled(!isLoaded)
                .opacity(isLoaded ? 1 : 0.35)       // disabled looks disabled (player review finding 8)
                .accessibilityLabel("Previous sentence")
                .accessibilityIdentifier("player.previous")
                Button {
                    isLoaded ? playback.toggle() : onPlay()
                } label: {
                    ZStack {
                        Image(systemName: isLoaded && playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: min(playSize, 64)))
                        if isLoaded && playback.isWaiting {
                            // On the accent-colored button, the theme's color for things on the accent
                            // (AmritBani breaker fix-review finding 7; player review finding 6).
                            ProgressView().tint(theme.onAccentColor)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .accessibilityLabel(playLabel)
                .accessibilityValue(isLoaded && playback.isWaiting ? String(localized: "Loading") : "")
                .accessibilityIdentifier("player.play")         // test names for the UI tests (#719)
                Button { playback.nextSentence() } label: {
                    Image(systemName: "forward.end.fill").font(.title2)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .disabled(!isLoaded)
                .opacity(isLoaded ? 1 : 0.35)
                .accessibilityLabel("Next sentence")
                .accessibilityIdentifier("player.next")
                Spacer(minLength: 8)
                Button { follow.toggle() } label: {
                    // The word where it fits (the iPad at any size), else the icon alone (AmritBani, #714).
                    ViewThatFits(in: .horizontal) {
                        Label("Follow", systemImage: follow ? "checkmark.circle.fill" : "circle")
                            .font(.caption)
                            .fixedSize()
                        Image(systemName: follow ? "checkmark.circle.fill" : "circle")
                    }
                    .frame(minWidth: 44, minHeight: 44)         // a full-size tap area (the sweep found 58 by 15, #719)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Follow along")
                .accessibilityValue(follow ? "On" : "Off")
                .accessibilityIdentifier("player.follow")
            }
            .foregroundStyle(theme.accentColor)
            if let fallback {
                Text(verbatim: fallback)
                    .font(.caption)
                    .foregroundStyle(theme.secondaryTextColor)
                    .multilineTextAlignment(.center)
            }
            voiceButton
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        // The player stops growing at the first accessibility text size, so the page keeps room to read; the
        // reader's text above it grows on (AmritBani, #714; #719).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)   // the bar as a group, its buttons inside keep their names
        .accessibilityIdentifier("player.bar")
        .background(theme.cardBackgroundColor.ignoresSafeArea(edges: .bottom))
        // VoiceOver hears the messages as they appear, not only when it lands on them (player review finding 8).
        .onChange(of: playback.problem) { _, problem in
            if isLoaded, let problem { AccessibilityNotification.Announcement(problem).post() }
        }
        .onChange(of: playback.stalled) { _, stalled in
            if isLoaded, stalled { AccessibilityNotification.Announcement(String(localized: "Waiting for the internet.")).post() }
        }
        .sheet(isPresented: $choosingVoice, onDismiss: {
            if addAfterClose {
                addAfterClose = false
                addFamilyVoice?.wrappedValue = true
            }
        }) {
            VoicesSheet(playback: playback, theme: theme, onAddFamilyVoice: offersFamilyVoice ? { addAfterClose = true } : nil)
        }
        #if DEBUG
        // Test aid: "-SVVoiceSheet YES" or "-SVOpen voiceSheet:<key>" opens the voice picker over the chapter, for
        // the simulator, which can't tap.
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            let routed = args.firstIndex(of: "-SVOpen").map { $0 + 1 < args.count && args[$0 + 1].hasPrefix("voiceSheet:") } ?? false
            if UserDefaults.standard.bool(forKey: "SVVoiceSheet") || routed { choosingVoice = true }
        }
        #endif
    }

    /// The chosen voice, as a button that opens the picker when there's more than one (AmritBani's Voice capsule).
    @ViewBuilder
    private var voiceButton: some View {
        if playback.hasVoiceChoice {
            Button { choosingVoice = true } label: {
                HStack(spacing: 6) {
                    Text("Voice: \(voice)")
                        .lineLimit(2)               // wraps at large text sizes, not cut off (AmritBani, #714; #719)
                        .multilineTextAlignment(.center)
                    Image(systemName: "chevron.up")
                        .font(.caption2.weight(.semibold))
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(theme.accentColor)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(Capsule().strokeBorder(theme.accentColor.opacity(0.5), lineWidth: 1))
                .contentShape(Capsule())
                .padding(.vertical, 4)              // a 44-point tap area with the padding
            }
            .accessibilityLabel("Voice")
            .accessibilityValue(voice)
            .accessibilityHint("Opens the voice list")
            .accessibilityIdentifier("player.voice")
        } else {
            Text(verbatim: voice)
                .font(.caption)
                .foregroundStyle(theme.secondaryTextColor)
                .lineLimit(1)
        }
    }

    /// Before this chapter is loaded, Play picks up at the saved place when there is one: it says Continue.
    private var playLabel: String {
        if isLoaded { return playback.isPlaying ? String(localized: "Pause") : String(localized: "Play") }
        return continueLine != nil ? String(localized: "Continue") : String(localized: "Play")
    }

    private var position: some View {
        let shown = dragging ? sliderValue : playback.time
        return VStack(spacing: 2) {
            Slider(value: $sliderValue,
                   in: 0...max(1, playback.duration),
                   onEditingChanged: { editing in
                       dragging = editing
                       if !editing { playback.seek(to: sliderValue) }
                   })
                .tint(theme.accentColor)
                .accessibilityLabel("Position")
                .accessibilityValue(clock(shown))
                .accessibilityAdjustableAction { direction in
                    // VoiceOver's swipe up and down: the slider's own drag path never reaches seek.
                    switch direction {
                    case .increment: playback.skip(15)
                    case .decrement: playback.skip(-15)
                    @unknown default: break
                    }
                }
            HStack {
                Text(clock(shown))
                Spacer()
                Text("-" + clock(max(0, playback.duration - shown)))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(theme.secondaryTextColor)
        }
        .onAppear { sliderValue = playback.time }
        .onChange(of: playback.time) { _, t in if !dragging { sliderValue = t } }
    }

    private var speedMenu: some View {
        Menu {
            Picker("Speed", selection: $playback.speed) {
                ForEach(PlaybackLogic.speeds, id: \.self) { Text(speedLabel($0)).tag($0) }
            }
        } label: {
            Text(speedLabel(playback.speed))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .fixedSize()                                // "1x" never breaks onto two lines (AmritBani, #714)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)   // a full-size tap area (the sweep found 18 by 18, #719)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Speed")
        .accessibilityValue(speedLabel(playback.speed))
        .accessibilityIdentifier("player.speed")
    }

    private func speedLabel(_ speed: Float) -> String {
        String(format: "%g", speed) + "x"    // 0.25x, 0.5x, 1x, 2x
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
