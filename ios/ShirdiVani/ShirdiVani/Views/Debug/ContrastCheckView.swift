#if DEBUG
import SwiftUI

/// Test aid for debug builds: "-SVOpen contrastCheck" shows text at known contrasts, in fixed colors that don't follow
/// the themes, so the UI tests' pixel check (AuditRules.contrastOnScreen) is checked against numbers that stay put
/// (WalkThroughTests.testPixelContrastMethod; test code review B1 and S3). The colors are Parchment's page and card
/// and the text colors it had before Dec 5, so the numbers are the first run's: 10.78:1 for the text, 2.86:1 for the
/// old accent, 4.59:1 for the new.
struct ContrastCheckView: View {
    private let page = Color(red: 0.961, green: 0.941, blue: 0.91)
    private let card = Color(red: 0.929, green: 0.906, blue: 0.867)
    private let text = Color(red: 0.243, green: 0.173, blue: 0.11)          // 10.78:1 on the card
    private let faint = Color(red: 0.757, green: 0.471, blue: 0.09)         // 2.86:1 on the card
    private let accent = Color(red: 0.572, green: 0.356, blue: 0.068)       // 4.59:1 on the card

    var body: some View {
        VStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 24) {
                Text(verbatim: "Known pass")
                    .font(.headline)
                    .foregroundStyle(text)
                    .accessibilityIdentifier("check.pass")
                Text(verbatim: "Known failure")
                    .font(.subheadline)
                    .foregroundStyle(faint)
                    .accessibilityIdentifier("check.fail")
                // A row read as one, as Home's are: a dark line over a faint one. The faint one decides.
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "A dark headline")
                        .font(.headline)
                        .foregroundStyle(text)
                    Text(verbatim: "and a faint line under it")
                        .font(.footnote)
                        .foregroundStyle(faint)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("check.row")
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(card))
            // A wide button on the page whose rounded card shows the page at its corners, as a list row's does. Its
            // short word decides, not the corners.
            Button {} label: {
                Text(verbatim: "Wide")
                    .font(.headline)
                    .foregroundStyle(accent)
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(card))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("check.wide")
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(page)
    }
}
#endif
