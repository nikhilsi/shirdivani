import XCTest

/// Sweeps (#719, from AmritBani's, #714). Debug build only: they use the launch aids. Run them on an iPhone and an
/// iPad Simulator. English only (the app has one language), so there's no language sweep.
/// - testSweep: every screen and sheet (TestAids.screens) at the default text size, the largest standard size and a
///   large accessibility size, with a screenshot of each and Apple's audit for cut-off text, missing labels and
///   small tap areas. At the accessibility size, the screens that scroll get a second look after one swipe up.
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
        var readerHeights: [String: CGFloat] = [:]
        for size in sizes {
            for screen in TestAids.screens {
                app = open(screen, extra: ["-UIPreferredContentSizeCategoryName", size.category, "-selectedTheme", "parchment"])
                if screen.name == "Chapter XI" {
                    readerHeights[size.name] = app.descendants(matching: .any).matching(identifier: "reader.block").firstMatch.frame.height
                }
                checkTitleFits("\(TestAids.device) \(size.name) \(screen.name)", size: size.name, findings: findings)
                try look(screen.name, size: size.name, findings: findings)
                // At the largest size, a second look after one swipe up on the screens that scroll: the first screenful
                // hid the rows lower down, where layouts break first (AmritBani, Dec 6).
                if size.name == "AX-XL" && screen.scrolls {
                    app.swipeUp()
                    sleep(3)                                // until the page stops moving
                    try look("\(screen.name) (scrolled)", size: size.name, findings: findings)
                }
                app.terminate()
            }
        }
        findings.report(to: self, title: "Sweep")
        // The audit's Dynamic Type flags on the reader's text are expected by test name (its own scale, AuditRules), so
        // check that it does grow: chapter XI's title block at AX-XL is at least half again its default height (test
        // code review nit).
        let grown = (readerHeights["AX-XL"] ?? 0) / max(1, readerHeights["default"] ?? 0)
        keepList(readerHeights.sorted { $0.key < $1.key }.map { "\($0.key): \(Int($0.value)) points" }, "Reader title block's height")
        XCTAssertGreaterThanOrEqual(grown, 1.5, "the reader's text grows at AX-XL (\(String(format: "%.2f", grown))x)")
        XCTAssertTrue(findings.issues.isEmpty, "\(findings.issues.count) sweep issues:\n" + findings.issues.joined(separator: "\n"))
    }

    /// A screenshot of what's on screen now and the audit for cut-off text, labels and tap areas. `screen` names it in
    /// the looked-at lists (SweepReviewed.swift): "Downloads", or "Downloads (scrolled)" for the second look. On a second
    /// look, the row at the top of the screen's list is noted first, since the audit can move the list
    /// (AuditRules.expectedReason).
    private func look(_ screen: String, size: String, findings: AuditFindings) throws {
        let label = "\(TestAids.device) \(size) \(screen)"
        keep(app, label)
        let listBefore = screen.hasSuffix("(scrolled)") ? app.listTopRow : nil
        try audit(app, label, for: [.textClipped, .sufficientElementDescription, .hitRegion], findings: findings) { issue in
            self.app.expectedReason(issue, screen: screen, size: size, listBefore: listBefore)
        }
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

    /// The screen's title is drawn by screenTitle and hidden from VoiceOver, so the audit can't see it cut off (the
    /// system's title under it is expected, AuditRules.isSystemTitle). So it's checked by size: at its smallest, 60% of
    /// the headline style at this text size (it stops growing at XXXL), with 8 points to spare on each side, it must fit
    /// between the top bar's buttons (#719 review S2).
    private func checkTitleFits(_ label: String, size: String, findings: AuditFindings) {
        let bar = app.navigationBars.firstMatch
        guard bar.exists, !bar.identifier.isEmpty else { return }
        let buttons = bar.buttons.allElementsBoundByIndex.map(\.frame).filter { !$0.isEmpty }
        let leading = buttons.filter { $0.midX < bar.frame.midX }.map(\.maxX).max() ?? bar.frame.minX
        let trailing = buttons.filter { $0.midX >= bar.frame.midX }.map(\.minX).min() ?? bar.frame.maxX
        let category: UIContentSizeCategory = size == "default" ? .large : .extraExtraExtraLarge
        let font = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
        let needed = (bar.identifier as NSString).size(withAttributes: [.font: font]).width * 0.6 + 16
        let room = trailing - leading
        if needed > room {
            findings.issues.append("\(label): textClipped: the title \"\(bar.identifier)\" needs \(Int(needed)) points at its smallest; "
                                   + "the top bar has \(Int(room)) between its buttons.")
        }
    }

    /// Apple's audit flagged nothing in search results' rows on Dec 5, keyboard up or put away, though each row's
    /// chapter line is the accent on the card (2.86:1 in Parchment by the theme's colors). So each text in the rows
    /// in the clear (not under a bar or the keyboard) is measured from the screenshot (AuditRules.textContrast), and
    /// one under 4.5:1 is an issue.
    private func measureSearchRows(_ label: String, findings: AuditFindings) {
        let shot = app.screenshot()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.'")).allElementsBoundByIndex
        for text in rows.flatMap({ $0.staticTexts.allElementsBoundByIndex }) where !text.label.isEmpty && text.isHittable && !app.isUnderABar(text) {
            guard let ratio = app.textContrast(app.measuredFrame(text), in: shot), ratio < 4.5 else { continue }
            findings.issues.append("\(label): contrast: Not flagged by the audit, measured from the screenshot. "
                                   + "\(app.describe(text)). Measures \(String(format: "%.2f", ratio)):1 on screen.")
        }
    }
}
