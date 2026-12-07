import SwiftUI

/// The voice picker (spec 3.3; step 7): every reader, where the recording comes from, and which chapters play in
/// another voice because this one's reading of them is incomplete. The same list opens from Voice under the player
/// (as a sheet, which closes on a choice) and from Settings. A choice is remembered, and a chapter playing carries
/// on in the new voice from the sentence it was at (PlaybackService.changeVoice).
///
/// AmritBani chooses its voice from a menu; a list has room for the credit and the chapters each voice lacks.
///
/// Family voices (#694, F6) follow the six, by name only. Opened from a chapter's player where the phone can time a
/// recording, the list ends with Add a family voice, for that chapter. Settings' list has no chapter, so it has none.
struct VoicesView: View {
    let playback: PlaybackService
    let theme: AppTheme
    /// Opened from the player: close once a voice is chosen.
    var closesOnChoice = false
    /// Add a family voice, the list's last entry (#694); nil leaves it out.
    var onAddFamilyVoice: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let chosen = playback.chosenVoice?.id
        List {
            Section {
                ForEach(playback.voiceChoices) { v in
                    Button {
                        playback.changeVoice(to: v.id)
                        if closesOnChoice { dismiss() }
                    } label: {
                        row(v, checked: v.id == chosen)
                    }
                    .accessibilityAddTraits(v.id == chosen ? .isSelected : [])
                    .listRowBackground(theme.cardBackgroundColor)
                }
                if let onAddFamilyVoice {
                    Button(action: onAddFamilyVoice) {
                        HStack(spacing: 12) {
                            Text("Add a family voice")
                                .font(.headline)
                                .foregroundStyle(theme.accentColor)
                            Spacer(minLength: 8)
                            Image(systemName: "plus")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(theme.accentColor)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("voices.addFamily")
                    .listRowBackground(theme.cardBackgroundColor)
                }
            } footer: {
                Text("Every voice reads the same text. Your choice is remembered.")
                    .foregroundStyle(theme.secondaryTextColor)   // the system's gray is under 4.5:1 on the light themes (#719)
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.backgroundColor)
        .screenTitle("Voice", theme: theme)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private func row(_ v: VoiceChoice, checked: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: v.name)
                    .font(.headline)
                    .foregroundStyle(theme.primaryTextColor)
                if !v.credit.isEmpty {
                    Text(verbatim: v.credit)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                }
                ForEach(v.fillIns, id: \.self) { line in
                    Text(verbatim: line)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "checkmark")
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.accentColor)
                .opacity(checked ? 1 : 0)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}

/// The voice list as a sheet over the chapter, from Voice under the player.
struct VoicesSheet: View {
    let playback: PlaybackService
    let theme: AppTheme
    /// Add a family voice (#694): the sheet closes, then the chapter opens the Add sheet. Nil leaves it out.
    var onAddFamilyVoice: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VoicesView(playback: playback, theme: theme, closesOnChoice: true, onAddFamilyVoice: onAddFamilyVoice.map { add in
                { add(); dismiss() }
            })
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .tint(theme.accentColor)
        .presentationDetents([.medium, .large])
    }
}
