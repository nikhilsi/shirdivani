import SwiftUI

/// A sentence to share: the card as an image, and the same words as text (spec 3.7; AmritBani's ShareItem).
struct ShareItem: Identifiable {
    let id = UUID()
    let image: UIImage?
    let text: String

    @MainActor
    static func make(unit: TextUnit, chapterLine: String, theme: AppTheme) -> ShareItem {
        let renderer = ImageRenderer(content: ShareCardView(words: FavoritesLogic.cardWords(unit), chapterLine: chapterLine,
                                                            theme: theme))
        renderer.scale = 3
        let text = FavoritesLogic.shareText(unit, chapterLine: chapterLine,
                                            bookName: String(localized: "Shri Sai Satcharitra"),
                                            sharedFrom: String(localized: "Shared from ShirdiVani"))
        return ShareItem(image: renderer.uiImage, text: text)
    }
}

/// The card: where the sentence is, the sentence, the book's name and the app's, in the reader's theme. AmritBani's
/// card, with the reader's serif type. It has no picture: AmritBani's has no place for one, and Baba's photograph
/// stays on the home screen and the lock screen (Nikhil, Dec 1).
struct ShareCardView: View {
    let words: String
    let chapterLine: String
    let theme: AppTheme

    var body: some View {
        VStack(spacing: 18) {
            Text(verbatim: chapterLine)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.accentColor)
            Text(verbatim: words)
                .font(.system(size: 22, design: .serif))
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.primaryTextColor)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
            Rectangle()
                .fill(theme.accentColor.opacity(0.3))
                .frame(width: 60, height: 1)
            Text("Shri Sai Satcharitra")
                .font(.system(size: 14, design: .serif).italic())
                .foregroundStyle(theme.secondaryTextColor)
            Text(verbatim: "ShirdiVani")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.accentColor.opacity(0.7))
        }
        .padding(32)
        .frame(width: 480)
        .background(theme.backgroundColor)
    }
}

/// The system share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let item: ShareItem

    func makeUIViewController(context: Context) -> UIActivityViewController {
        var items: [Any] = []
        if let image = item.image { items.append(image) }
        items.append(item.text)
        return UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
