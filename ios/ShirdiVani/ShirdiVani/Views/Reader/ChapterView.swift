import SwiftUI

/// A plain view of one reading's text, in order (step 2). The reader that follows the voice, with the
/// highlight, Follow and tap to play, is step 3 (#679).
struct ChapterView: View {
    let key: String
    let dataService: DataService
    let theme: AppTheme
    let settings: AppSettings

    var body: some View {
        Group {
            if let chapter = dataService.chapter(key: key) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(chapter.paragraphs, id: \.first?.id) { paragraph in
                            block(paragraph, chapter: chapter)
                        }
                    }
                    .padding()
                }
            } else {
                Text("This chapter couldn't be read.")
                    .foregroundStyle(theme.secondaryTextColor)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.backgroundColor)
        .navigationTitle(dataService.summary(key: key)?.chapterLine ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var bodyFont: Font { .system(size: settings.scaledFontSize, design: .serif) }

    @ViewBuilder
    private func block(_ units: [TextUnit], chapter: Chapter) -> some View {
        switch units.first?.kind {
        case .title:
            VStack(spacing: 6) {
                Text(verbatim: chapter.chapterLine)
                    .font(.system(size: settings.scaledFontSize * 1.3, weight: .semibold, design: .serif))
                Text(verbatim: chapter.title)
                    .font(.system(size: settings.scaledFontSize * 0.9, design: .serif))
                    .foregroundStyle(theme.secondaryTextColor)
            }
            .foregroundStyle(theme.primaryTextColor)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
        case .summary:
            VStack(alignment: .leading, spacing: 4) {
                ForEach(units.flatMap(\.parts), id: \.self) { part in
                    Text(verbatim: part)
                        .font(.system(size: settings.scaledFontSize * 0.85, design: .serif).italic())
                        .foregroundStyle(theme.secondaryTextColor)
                }
            }
        case .heading:
            Text(verbatim: units.map(\.text).joined(separator: " "))
                .font(.system(size: settings.scaledFontSize * 1.05, weight: .semibold, design: .serif))
                .foregroundStyle(theme.primaryTextColor)
                .padding(.top, 8)
        case .closing:
            VStack(spacing: 2) {
                ForEach(units.flatMap(\.parts), id: \.self) { part in
                    Text(verbatim: part)
                }
            }
            .font(.system(size: settings.scaledFontSize * 0.9, design: .serif).italic())
            .foregroundStyle(theme.secondaryTextColor)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        case .note:
            Text(verbatim: units.map(\.text).joined(separator: " "))
                .font(.system(size: settings.scaledFontSize * 0.8, design: .serif))
                .foregroundStyle(theme.secondaryTextColor)
        default:
            Text(verbatim: units.map(\.text).joined(separator: " "))
                .font(bodyFont)
                .foregroundStyle(theme.primaryTextColor)
                .lineSpacing(4)
        }
    }
}
