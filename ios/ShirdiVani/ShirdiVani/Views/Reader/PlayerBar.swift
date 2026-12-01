import SwiftUI

/// The player at the bottom of a chapter (spec 3.3), adapted from AmritBani's PlayerBar: play and pause, the
/// previous and next sentence, the position, the speed, the voice, and the Follow switch that keeps the lit
/// sentence in view. Before this chapter is loaded it offers to continue from the saved place, or start over.
/// The lock screen keeps 15-second skips. The voice picker arrives with the other voices in step 7 (#683).
struct PlayerBar: View {
    /// The Play button follows the text size, up to 64 pt (AmritBani breaker finding 8).
    @ScaledMetric(relativeTo: .title2) private var playSize: CGFloat = 48
    @Bindable var playback: PlaybackService
    let theme: AppTheme
    /// This chapter is the one loaded in the player.
    let isLoaded: Bool
    let voice: String
    /// The saved sentence's first words, shown before playback starts when there's a place to continue from.
    let continueLine: String?
    let onPlay: () -> Void
    let onStartOver: () -> Void
    @Binding var follow: Bool

    /// The slider's own value: it follows the clock while you're not touching it. A binding rebuilt with the bar
    /// ten times a second during play lost the drag (AmritBani phone test round 2).
    @State private var sliderValue: Double = 0
    @State private var dragging = false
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
                HStack(spacing: 12) {
                    Text("Continue from: \(continueLine)")
                        .lineLimit(1)
                        .foregroundStyle(theme.secondaryTextColor)
                    Spacer(minLength: 4)
                    Button(action: onStartOver) {
                        Text("Start over")
                            .frame(minWidth: 44, minHeight: 44)      // a full touch target (player review finding 8)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(theme.accentColor)
                }
                .font(.footnote)
            }
            HStack {
                speedMenu
                Spacer(minLength: 8)
                Button { playback.previousSentence() } label: {
                    Image(systemName: "backward.end.fill").font(.title2)
                }
                .disabled(!isLoaded)
                .opacity(isLoaded ? 1 : 0.35)       // disabled looks disabled (player review finding 8)
                .accessibilityLabel("Previous sentence")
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
                Button { playback.nextSentence() } label: {
                    Image(systemName: "forward.end.fill").font(.title2)
                }
                .disabled(!isLoaded)
                .opacity(isLoaded ? 1 : 0.35)
                .accessibilityLabel("Next sentence")
                Spacer(minLength: 8)
                Button { follow.toggle() } label: {
                    if typeSize.isAccessibilitySize {
                        Image(systemName: follow ? "checkmark.circle.fill" : "circle")
                    } else {
                        Label("Follow", systemImage: follow ? "checkmark.circle.fill" : "circle")
                            .font(.caption)
                    }
                }
                .accessibilityLabel("Follow along")
                .accessibilityValue(follow ? "On" : "Off")
            }
            .foregroundStyle(theme.accentColor)
            Text(verbatim: voice)
                .font(.caption)
                .foregroundStyle(theme.secondaryTextColor)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(theme.cardBackgroundColor.ignoresSafeArea(edges: .bottom))
        // VoiceOver hears the messages as they appear, not only when it lands on them (player review finding 8).
        .onChange(of: playback.problem) { _, problem in
            if isLoaded, let problem { AccessibilityNotification.Announcement(problem).post() }
        }
        .onChange(of: playback.stalled) { _, stalled in
            if isLoaded, stalled { AccessibilityNotification.Announcement(String(localized: "Waiting for the internet.")).post() }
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
        }
        .accessibilityLabel("Speed")
        .accessibilityValue(speedLabel(playback.speed))
    }

    private func speedLabel(_ speed: Float) -> String {
        String(format: "%g", speed) + "x"    // 0.25x, 0.5x, 1x, 2x
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
