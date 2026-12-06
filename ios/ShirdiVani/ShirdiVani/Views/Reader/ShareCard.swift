import LinkPresentation
import SwiftUI

/// A sentence to share: the card as an image, and the same words as text (spec 3.7; AmritBani's ShareItem).
struct ShareItem: Identifiable {
    let id = UUID()
    let image: UIImage?
    let text: String
    /// The share sheet's heading over the card: where the sentence is, the chapter first, since a long heading is
    /// cut short at its end.
    var title: String = ""

    @MainActor
    static func make(unit: TextUnit, chapterLine: String, theme: AppTheme) -> ShareItem {
        let renderer = ImageRenderer(content: ShareCardView(words: FavoritesLogic.cardWords(unit), chapterLine: chapterLine,
                                                            theme: theme))
        renderer.scale = 3
        let text = FavoritesLogic.shareText(unit, chapterLine: chapterLine,
                                            bookName: String(localized: "Shri Sai Satcharitra"),
                                            sharedFrom: String(localized: "Shared from ShirdiVani"))
        return ShareItem(image: renderer.uiImage, text: text,
                         title: String(localized: "\(chapterLine), Shri Sai Satcharitra"))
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
                // The full accent: at 70% it was about 2.9:1 on Parchment's page; the accent on the page passes
                // 4.5:1 in every theme (check_theme_contrast.py, accent on page; #719 phase 2 report).
                .foregroundStyle(theme.accentColor)
        }
        .padding(32)
        .frame(width: 480)
        .background(theme.backgroundColor)
    }
}

/// The system share sheet. The card goes through CardSource, so the sheet's heading shows the card rather than the
/// first words of the text (step 9 review finding 6).
struct ShareSheet: UIViewControllerRepresentable {
    let item: ShareItem

    func makeUIViewController(context: Context) -> UIActivityViewController {
        var items: [Any] = []
        if let image = item.image { items.append(CardSource(image: image, title: item.title)) }
        items.append(item.text)
        return UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// The card for the share sheet: the image itself to every app, and the card as the sheet's preview.
final class CardSource: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String

    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { image }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { image }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.imageProvider = NSItemProvider(object: image)
        metadata.iconProvider = NSItemProvider(object: image)
        return metadata
    }
}
