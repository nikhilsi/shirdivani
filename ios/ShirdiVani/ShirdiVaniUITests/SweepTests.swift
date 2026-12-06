import XCTest

/// Sweeps (#719, from AmritBani's, #714). Debug build only: they use the launch aids. Run them on an iPhone and an
/// iPad Simulator. English only (the app has one language), so there's no language sweep.
/// - testSweep: every screen and sheet (TestAids.screens) at the default text size, the largest standard size and a
///   large accessibility size, with a screenshot of each and Apple's audit for cut-off text, missing labels and
///   small tap areas.
/// - testThemes: the same screens in all four themes, with the audit for contrast. The screenshot's pixels decide
///   a contrast flag (AuditRules), and what they overrule is listed. Search results' rows, which the audit doesn't
///   flag, are measured from the screenshot too.
final class SweepTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
    }

    override func tearDown() {
        app?.terminate()
    }

    private let sizes: [(name: String, category: String)] = [
        ("default", "UICTContentSizeCategoryL"),
        ("XXXL", "UICTContentSizeCategoryXXXL"),
        ("AX-XL", "UICTContentSizeCategoryAccessibilityXL"),
    ]

    func testSweep() throws {
        let findings = AuditFindings()
        for size in sizes {
            for screen in TestAids.screens {
                app = open(screen, extra: ["-UIPreferredContentSizeCategoryName", size.category, "-selectedTheme", "parchment"])
                let label = "\(TestAids.device) \(size.name) \(screen.name)"
                keep(app, label)
                try audit(app, label, for: [.textClipped, .sufficientElementDescription, .hitRegion], findings: findings) { issue in
                    self.app.expectedReason(issue, screen: screen.name, size: size.name)
                }
                app.terminate()
            }
        }
        findings.report(to: self, title: "Sweep")
        XCTAssertTrue(findings.issues.isEmpty, "\(findings.issues.count) sweep issues:\n" + findings.issues.joined(separator: "\n"))
    }

    func testThemes() throws {
        let findings = AuditFindings()
        for theme in ["sattva", "parchment", "dusk", "lotus"] {
            for screen in TestAids.screens {
                app = open(screen, extra: ["-selectedTheme", theme, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
                let label = "\(TestAids.device) \(theme) \(screen.name)"
                keep(app, label)
                try audit(app, label, for: .contrast, findings: findings) { issue in
                    self.app.expectedReason(issue, screen: screen.name, size: "default")
                }
                if screen.name.hasPrefix("Search results") { measureSearchRows(label, findings: findings) }
                app.terminate()
            }
        }
        findings.report(to: self, title: "Theme")
        XCTAssertTrue(findings.issues.isEmpty, "\(findings.issues.count) theme issues:\n" + findings.issues.joined(separator: "\n"))
    }

    /// Apple's audit flagged nothing in search results' rows on Dec 5, keyboard up or put away, though each row's
    /// chapter line is the accent on the card (2.86:1 in Parchment by the theme's colors). So each text in the rows
    /// in the clear (not under a bar or the keyboard) is measured from the screenshot (AuditRules.textContrast), and
    /// one under 4.5:1 is an issue.
    private func measureSearchRows(_ label: String, findings: AuditFindings) {
        let shot = app.screenshot()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.'")).allElementsBoundByIndex
        for text in rows.flatMap({ $0.staticTexts.allElementsBoundByIndex }) where !text.label.isEmpty && text.isHittable && !app.isUnderABar(text) {
            guard let ratio = app.textContrast(text.frame, in: shot), ratio < 4.5 else { continue }
            findings.issues.append("\(label): contrast: Not flagged by the audit, measured from the screenshot. "
                                   + "\(app.describe(text)). Measures \(String(format: "%.2f", ratio)):1 on screen.")
        }
    }
}
