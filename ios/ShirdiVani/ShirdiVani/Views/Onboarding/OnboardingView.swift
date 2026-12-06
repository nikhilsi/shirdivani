import SwiftUI

struct OnboardingPage {
    let icon: String
    let title: String
    let description: String
}

/// First-launch pages, in AmritBani's layout: what the app is, the parayan, and Settings. The text is a draft for
/// Nikhil's OK (docs/app-text-for-review.md, O1 to O3).
struct OnboardingView: View {
    let onComplete: () -> Void

    @State private var currentPage = OnboardingView.startPage

    /// Test aid for debug builds: launch with "-SVOnboardingPage 1" to open on the second page.
    private static var startPage: Int {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-SVOnboardingPage"), i + 1 < args.count, let n = Int(args[i + 1]) { return n }
        #endif
        return 0
    }

    private let gold = Color(red: 0.95, green: 0.62, blue: 0.12)

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            icon: "book.closed.fill",
            title: "ShirdiVani",
            description: String(localized: "Read Shri Sai Satcharitra while it is read aloud. The sentence being read is highlighted. Reading works without internet. It's free. There are no ads and no sign\u{2011}in.")
        ),
        OnboardingPage(
            icon: "calendar",
            title: String(localized: "Parayan"),
            description: String(localized: "Pick a 7-day saptah, Thursday to Thursday in 8 days, or a chapter a day. The home screen shows today's chapters. You can also open the book at a random passage.")
        ),
        OnboardingPage(
            icon: "gearshape.fill",
            title: String(localized: "Settings"),
            description: String(localized: "The gear at the top right holds your choices. Pick a theme and a text size there. ShirdiVani also follows your phone's text size.")
        )
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $currentPage) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                    OnboardingPageView(page: page, tint: gold)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button(action: {
                if currentPage < pages.count - 1 {
                    withAnimation { currentPage += 1 }
                } else {
                    onComplete()
                }
            }) {
                Text(currentPage < pages.count - 1 ? "Next" : "Get started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(gold)
                    .foregroundStyle(.black)      // white on this gold failed contrast (AmritBani's breaker finding 9)
                    .cornerRadius(14)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)

            if currentPage < pages.count - 1 {
                // A full-size tap area, and 70% of the text color: the sweep found Skip at 30 by 18 points, and the
                // system's secondary gray at 3.43:1 (#719). 70% of the text color is about 8:1 in light and dark.
                Button { onComplete() } label: {
                    Text("Skip")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .font(.subheadline)
                .foregroundStyle(Color.primary.opacity(0.7))
                .padding(.bottom, 8)
            } else {
                Spacer()
                    .frame(height: 52)              // Skip's height, so Get started stays where Next was
            }
        }
        .background(Color(.systemBackground))
    }
}

struct OnboardingPageView: View {
    let page: OnboardingPage
    let tint: Color

    var body: some View {
        // Scrolls, so the words aren't cut off at the largest text sizes. At least a page tall, so at normal
        // sizes it sits about a third of the way down (AmritBani's breaker finding 8 and review finding 9).
        GeometryReader { proxy in
        ScrollView {
        VStack(spacing: 20) {
            Spacer(minLength: 24)
            Image(systemName: page.icon)
                .font(.system(size: 64))
                .foregroundStyle(tint)
                .padding(.bottom, 8)
            Text(page.title)
                .font(.title)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(page.description)
                .font(.title3)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .frame(maxWidth: 560)
                .padding(.horizontal, 24)
            Spacer(minLength: 24)
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
        }
    }
}
