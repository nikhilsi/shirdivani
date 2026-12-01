import SwiftUI

/// About, in AmritBani's layout. The text is a draft for Nikhil's OK (docs/app-text-for-review.md, A1 to A6).
struct AboutView: View {
    let theme: AppTheme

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
                        .font(.system(size: 24, weight: .bold, design: .serif))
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
                linkRow(String(localized: "saibaba.org"), url: "https://www.saibaba.org")

                divider
                section(String(localized: "Readers"), String(localized: "Six readers read the book aloud. Avani Pandya, Nergish Nirmal Udhas, Sai Deodhar and Surekha Pandurangan read for their own podcasts. Two more readings come from the Om Sai SatCharitra and Sai Anand Foundation podcasts."))

                divider
                section(String(localized: "The photograph"), String(localized: "The photograph of Shri Sai Baba was taken in Shirdi around 1915. It is in the public domain."))
                linkRow(String(localized: "The photograph on Wikimedia Commons"), url: "https://commons.wikimedia.org/wiki/File:Shirdi_sai2.jpg")

                divider
                section(String(localized: "Privacy"), String(localized: "ShirdiVani does not collect anything about you. Your settings and your place in the book stay on your phone. The app uses the internet only for recordings."))

                divider
                linkRow(String(localized: "Write to us: support@shirdivani.app"), url: "mailto:support@shirdivani.app")
            }
            .padding()
        }
        .background(theme.backgroundColor)
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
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

    private func linkRow(_ title: String, url: String) -> some View {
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
        }
        .accessibilityLabel(title)
    }
}
