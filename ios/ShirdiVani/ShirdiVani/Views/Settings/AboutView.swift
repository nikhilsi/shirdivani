import SwiftUI

/// About, in AmritBani's layout. The text is a draft for Nikhil's OK (docs/app-text-for-review.md, A1 to A6).
/// The readers come from the voice catalog, each with where its recording comes from, so About never names a
/// reader or a count the app doesn't have (voices review, finding 8).
struct AboutView: View {
    let theme: AppTheme
    let voices: [Voice]
    /// The app's name grows with the text size, from 24 points at the default (the audit found it fixed, #719).
    @ScaledMetric(relativeTo: .title2) private var nameSize: CGFloat = 24

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 8) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(theme.accentColor)
                    Text("ShirdiVani")
                        .font(.system(size: nameSize, weight: .bold, design: .serif))
                        .foregroundStyle(theme.primaryTextColor)
                    Text("Version \(appVersion) (\(buildNumber))")
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)

                divider
                section(String(localized: "About"), String(localized: "ShirdiVani is a free app for reading Shri Sai Satcharitra while it is read aloud. The sentence being read is highlighted. There are no ads and no sign\u{2011}in. The app doesn't track you."))

                divider
                section(String(localized: "The book"), String(localized: "Govind Raghunath Dabholkar wrote Shri Sai Satcharitra in Marathi verse. Shri Sai Baba gave him the name Hemadpant. The book was published in 1930. N.V. Gunaji's English came out in 1944."))

                divider
                section(String(localized: "The text"), String(localized: "The English text comes from saibaba.org, the site of the Shirdi Sai Baba Sanstha, USA. ShirdiVani fixes typing slips and follows the wording the readers use. Every change is listed in ShirdiVani's public code."))
                // VoiceOver hears what the site is, in the words above: the audit found "saibaba.org" alone not
                // human-readable (#719). The visible words stay, and the label starts with them.
                linkRow(String(localized: "saibaba.org"), url: "https://www.saibaba.org",
                        label: String(localized: "saibaba.org, the site of the Shirdi Sai Baba Sanstha, USA"))

                if !voices.isEmpty {
                    divider
                    readers
                }

                divider
                section(String(localized: "The photograph"), String(localized: "The photograph of Shri Sai Baba was taken in Shirdi around 1915. It is in the public domain."))
                linkRow(String(localized: "The photograph on Wikimedia Commons"), url: "https://commons.wikimedia.org/wiki/File:Shirdi_sai2.jpg")

                divider
                // A5 names the family's recordings since family voices (#694), approved by Nikhil on Dec 6, 2026.
                section(String(localized: "Privacy"), String(localized: "ShirdiVani does not collect anything about you. Your settings, your favorites, your family's recordings and your place in the book stay on your phone. The app uses the internet only for recordings."))

                divider
                linkRow(String(localized: "Write to us: support@shirdivani.app"), url: "mailto:support@shirdivani.app")
            }
            .padding()
        }
        .background(theme.backgroundColor)
        .screenTitle("About", theme: theme)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    /// Each voice in the catalog, with where its recording comes from.
    private var readers: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Readers")
                .font(.headline)
                .foregroundStyle(theme.primaryTextColor)
            ForEach(voices) { v in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: v.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.primaryTextColor)
                    if let credit = v.credit {
                        Text(verbatim: credit)
                            .font(.subheadline)
                            .foregroundStyle(theme.secondaryTextColor)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var divider: some View {
        Divider().background(theme.secondaryTextColor.opacity(0.3))
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title)
                .font(.headline)
                .foregroundStyle(theme.primaryTextColor)
            Text(verbatim: text)
                .font(.subheadline)
                .foregroundStyle(theme.secondaryTextColor)
                .lineSpacing(3)
        }
    }

    private func linkRow(_ title: String, url: String, label: String? = nil) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                Text(verbatim: title)
                    .font(.subheadline)
                    .foregroundStyle(theme.accentColor)
                Spacer()
                Image(systemName: "arrow.up.right.square")
                    .font(.caption)
                    .foregroundStyle(theme.accentColor)
            }
            // The whole row is the tap area, at least 44 points tall (the sweep found 19, #719; as AmritBani's).
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label ?? title)
    }
}
