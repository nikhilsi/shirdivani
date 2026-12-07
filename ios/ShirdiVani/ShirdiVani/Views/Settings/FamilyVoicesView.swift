import SwiftUI
import UIKit

/// Settings, Family voices (#694, docs/family-voice-spec.md): every family recording, by voice and chapter. Share
/// sends the recording to family; Send to Nikhil, in TestFlight builds only (F5), sends it with a short note so Nikhil
/// can see how the timing went; Remove deletes it after asking. The words are the spec's, approved by Nikhil on Dec 6,
/// 2026. AmritBani's FamilyVoicesView, with its review's fixes: Remove stops the player when it holds that recording
/// (finding 4), a shared file is named "Mataji, Chapter XI" (finding 12), and VoiceOver reads each row's actions by
/// its name and chapter (finding 13).
struct FamilyVoicesView: View {
    let dataService: DataService
    let playback: PlaybackService
    let theme: AppTheme

    @State private var removing: FamilyRecording?
    @Environment(\.dismiss) private var dismiss

    private var family: FamilyVoiceStore { playback.family }
    private var device: String { UIDevice.current.model }

    var body: some View {
        List {
            Section {
                ForEach(FamilyVoiceLogic.rows(family.index, order: dataService.index?.chapters.map(\.key) ?? [])) { r in
                    row(r)
                }
            } footer: {
                Text("Family voices stay on this \(device) and in its iCloud backup.")
                    .foregroundStyle(theme.secondaryTextColor)   // the system's gray is under 4.5:1 on the light themes (#719)
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.backgroundColor)
        .screenTitle("Family voices", theme: theme)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        // The last recording removed: back to Settings, where the row is gone too (review, nit 6).
        .onChange(of: family.recordings.isEmpty) { _, empty in
            if empty { dismiss() }
        }
        .confirmationDialog(removing.map { String(localized: "Remove \(family.name(of: $0))'s recording of \(chapterLine($0))? It's deleted from this \(device).") } ?? "",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { r in
            Button("Remove", role: .destructive) { remove(r) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func chapterLine(_ r: FamilyRecording) -> String {
        dataService.summary(key: r.chapter)?.chapterLine ?? r.chapter
    }

    private func row(_ r: FamilyRecording) -> some View {
        let name = family.name(of: r)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: name)
                    .font(.headline)
                    .foregroundStyle(theme.primaryTextColor)
                Text(verbatim: "\(chapterLine(r)) · \(Self.length(r.seconds))")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryTextColor)
            }
            Spacer(minLength: 8)
            Menu {
                let url = family.url(of: r)
                ShareLink("Share", item: url)
                if Self.isTestFlight {
                    ShareLink("Send to Nikhil", item: url, message: Text(verbatim: note(r)))
                }
                Button("Remove", role: .destructive) { removing = r }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(theme.accentColor)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            // Two of one person's recordings differ by their chapter.
            .accessibilityLabel(Text(verbatim: "\(name), \(chapterLine(r))"))
            .accessibilityIdentifier("familyVoices.menu")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("familyVoices.row")
        .listRowBackground(theme.cardBackgroundColor)
    }

    /// "13m 5s", or "1h 2m" past an hour: the system's own short form.
    private static func length(_ seconds: Double) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: seconds) ?? ""
    }

    /// The note sent with Send to Nikhil (the spec's words): the chapter, the voice, how long, how many sentences are
    /// highlighted, the app and iOS.
    private func note(_ r: FamilyRecording) -> String {
        let app = Bundle.main.infoDictionary
        let version = "\(app?["CFBundleShortVersionString"] as? String ?? "") (\(app?["CFBundleVersion"] as? String ?? ""))"
        let total = r.timing == .timed ? r.total : (dataService.summary(key: r.chapter)?.units ?? 0)
        return String(localized: "ShirdiVani family voice: \(chapterLine(r)), \(family.name(of: r)), \(Int((r.seconds / 60).rounded())) min. \(r.isTimed ? r.lit : 0) of \(total) sentences highlighted. App \(version), iOS \(UIDevice.current.systemVersion).")
    }

    /// A TestFlight build (F5). Its receipt is the sandbox's, as a development build's is too, but App Store
    /// distribution strips the provisioning profile from the app, and a development build (Xcode's, on a device or the
    /// Simulator) keeps it. So the sandbox receipt with no profile is TestFlight and nothing else: never the App Store
    /// (its receipt is "receipt") and never a build from Xcode. A debug build never shows it, except for the sweeps'
    /// "-SVTestFlight YES" (FamilyVoiceDebug).
    static var isTestFlight: Bool {
        #if DEBUG
        return FamilyVoiceDebug.showsSendToNikhil
        #elseif targetEnvironment(simulator)
        return false
        #else
        guard Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" else { return false }
        return Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") == nil
        #endif
    }

    /// A recording the player holds stops first, so the player never reads a deleted file (AmritBani review,
    /// finding 4), and its places pick up by unit (PlaybackService.release). A voice chosen and gone with its last
    /// recording leaves the choice at the default.
    private func remove(_ r: FamilyRecording) {
        playback.release(r)
        family.remove(r.number)
        playback.forgetRemovedVoice()
    }
}
