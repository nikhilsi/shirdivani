import SwiftUI

/// Shown above a chapter's player when another chapter is playing, so there's always a way to see and stop what
/// is playing (player review finding 2). Ported from AmritBani's strip, which has Pause; here the chapter's name
/// also takes the screen to the chapter playing.
struct PlayingElsewhereStrip: View {
    let playback: PlaybackService
    let theme: AppTheme
    let onGoTo: (String) -> Void

    var body: some View {
        if let other = playback.now {
            HStack {
                Button { onGoTo(other.key) } label: {
                    HStack {
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(theme.accentColor)
                        Text("Playing: \(other.chapterLine) · \(other.title)")
                            .font(.footnote)
                            .foregroundStyle(theme.secondaryTextColor)
                            .lineLimit(1)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the chapter playing")
                Spacer()
                Button("Pause") { playback.pause() }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.accentColor)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .padding(.horizontal, 16)
            .background(theme.cardBackgroundColor)
        }
    }
}
