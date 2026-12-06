import XCTest
import UIKit

/// Rules the accessibility audits share (WalkThroughTests and SweepTests), from AmritBani's AuditRules.swift
/// (Dec 5, #714), adapted for ShirdiVani (#719).
extension XCUIApplication {
    /// Whether the element is page content passing under a bar or off the screen, which the audit measures
    /// against the bar. At the top: reaching up under the top bar. At the bottom: reaching into the player or
    /// the search field, or the 16 points above them where iOS fades the page out. Only a bar that can be
    /// tapped counts, so the page's player behind an open sheet doesn't hide the sheet's own rows (AmritBani
    /// review, Dec 5). An element in a bar's own accessibility tree is never skipped.
    ///
    /// ShirdiVani's change: a lower bar counts only when it sits in the lower half of the window. On the iPad
    /// the search field is in the top bar, and counting it as a lower bar would skip everything below it.
    func isUnderABar(_ element: XCUIElement) -> Bool {
        let frame = element.frame
        let window = windows.firstMatch.frame
        let topBar = navigationBars.firstMatch
        let lowerBars = [descendants(matching: .any)["player.bar"], searchFields.firstMatch]
            .filter { $0.exists && $0.frame.minY > window.midY }
        // On a bar means inside its accessibility tree, not just within its frame: a page sentence scrolled under
        // the player lies within the player's frame but isn't part of it.
        let onABar = ([topBar] + lowerBars).contains { bar in
            bar.exists && (element.label.isEmpty
                ? bar.frame.contains(frame)
                : bar.descendants(matching: .any).matching(NSPredicate(format: "label == %@", element.label)).firstMatch.exists)
        }
        if onABar { return false }
        if frame.minY < window.minY || frame.maxY > window.maxY { return true }
        if topBar.exists && topBar.isHittable && frame.minY < topBar.frame.maxY { return true }
        return lowerBars.contains { bar in
            bar.isHittable && frame.maxY > bar.frame.minY - 16
        }
    }

    /// The contrast of the element's text as drawn, from the screenshot, or nil when it can't be measured.
    /// Apple's audit misreads text on iOS 26 see-through glass (AmritBani's Options panel, Dec 5: flagged at what
    /// the pixels show as 5:1 to 14:1), so a contrast issue counts only when this agrees. On the strict side:
    /// only text is measured, never a whole row; for a button or row it's the faintest of the texts inside it.
    /// In each text's frame, the largest group of colors is what's behind the text, and the text's contrast is
    /// what the most different 0.5% of the pixels reach.
    func contrastOnScreen(of element: XCUIElement, in screenshot: XCUIScreenshot) -> Double? {
        var texts = element.elementType == .staticText ? [element] : element.staticTexts.allElementsBoundByIndex
        // A button whose label is one text has no text inside it to measure: measure the button. A row whose texts
        // are joined into one label (SwiftUI joins them with ", ") isn't one text: measured whole, its darkest text
        // would speak for its faintest, so it can't be measured and the issue stands (ShirdiVani, #719).
        if texts.isEmpty && element.elementType == .button && !element.label.isEmpty && !element.label.contains(", ") {
            texts = [element]
        }
        let ratios = texts.map { textContrast($0.frame, in: screenshot) }
        guard !ratios.isEmpty, !ratios.contains(where: { $0 == nil }) else { return nil }
        return ratios.compactMap { $0 }.min()
    }

    /// The contrast of the text in a frame of the screenshot, as above. Internal so the method's own check
    /// (WalkThroughTests.testPixelContrastMethod) can measure a known pass and a known failure.
    func textContrast(_ frame: CGRect, in screenshot: XCUIScreenshot) -> Double? {
        guard let crop = Pixels(frame, in: screenshot) else { return nil }
        let pixels = crop.rgba
        // What's behind the text: the largest group of colors (16 steps a channel), by its average.
        var groups: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
            let key = (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4)
            let old = groups[key] ?? (0, 0, 0, 0)
            groups[key] = (old.count + 1, old.r + r, old.g + g, old.b + b)
        }
        guard let background = groups.values.max(by: { $0.count < $1.count }) else { return nil }
        let n = Double(background.count)
        let behind = Pixels.luminance(Double(background.r) / n, Double(background.g) / n, Double(background.b) / n)
        // The text: the pixels that differ most from it. Take the contrast that the most different 0.5% of the
        // frame reach (at least 20 pixels), so the text's own core decides and a stray pixel doesn't. Grouping
        // the text's colors too misread glass and wide headings (AmritBani's second review and the run after).
        var ratios: [Double] = []
        ratios.reserveCapacity(crop.width * crop.height)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let l = Pixels.luminance(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2]))
            ratios.append((max(l, behind) + 0.05) / (min(l, behind) + 0.05))
        }
        ratios.sort(by: >)
        let k = min(ratios.count - 1, max(20, ratios.count / 200))
        return ratios[k]
    }

    /// Whether the element is the system's own screen title. AmritBani draws its title itself, shrinking to fit
    /// (screenTitle), and leaves the system's in place, not drawn, for VoiceOver and the back button, so the audit
    /// measures one no one sees. ShirdiVani still draws the system's title, cut off with "..." when long (such
    /// as "Chapters XLIII & XLIV"), so no test skips it yet. Kept for when screenTitle comes over.
    func isSystemTitle(_ element: XCUIElement) -> Bool {
        guard element.elementType == .staticText, !element.label.isEmpty else { return false }
        return navigationBars.allElementsBoundByIndex.contains { bar in
            element.label == bar.identifier && bar.frame.insetBy(dx: -1, dy: -1).contains(element.frame)
        }
    }

    /// Whether the element is in the container's accessibility tree. Not by frame, as AmritBani's isInside went: a
    /// tall paragraph's frame reaches down under the player, so by frame the player's own labels counted as the
    /// reader's (first audit run, Dec 5).
    func isInTree(_ element: XCUIElement, of container: XCUIElement) -> Bool {
        container.exists && container.descendants(matching: element.elementType).allElementsBoundByIndex
            .contains { $0.frame == element.frame && $0.label == element.label }
    }

    /// The issues expected on any screen, each with its reason (#719), or nil. Narrow on purpose: each names its
    /// element or its area. Never widen one to turn a run green; find the cause first. `screen` and `size` name the
    /// screen for the looked-at list (SweepReviewed.swift).
    /// - Contrast on page content passing under the top bar, the search field or the player, or off the screen,
    ///   which the audit measures against the bar or iOS's scroll-edge fade (isUnderABar). Text in the clear
    ///   reading area, and anything in a bar's own tree, is always checked.
    /// - The reader's text (test name "reader.block") grows with the iPhone's text size through the app's own
    ///   scale (ContentView's dynamicTypeScale), up to 48 points so the largest sizes still draw (reader review
    ///   finding 1). The audit can't see that scale.
    /// - The theme samples ("Aa") and the small and large letters at the ends of the text size slider ("A") are
    ///   pictures of a setting, drawn at a fixed size.
    /// - Home's Continue line shows the first words of the sentence on one line, on purpose (spec 3.1).
    /// - A favorite's or a search result's row shows up to four lines of its sentence, on purpose; the whole
    ///   sentence is a tap away (step 9 review finding 5).
    /// - The voice sheet cuts its rows off at its lower edge until they're scrolled up; the audit flags them without
    ///   naming one (as AmritBani's Options panel, Dec 5).
    /// - Cut-off flags a person has looked at in the screenshot and found whole (SweepReviewed.swift).
    /// - The system's own controls, which the app neither draws nor sizes: the search field's Clear text button,
    ///   and the keyboard's empty typing-prediction slots.
    func expectedReason(_ issue: XCUIAccessibilityAuditIssue, screen: String, size: String) -> String? {
        guard let element = issue.element else {
            return issue.auditType == .textClipped && screen == "Voice sheet" ? "rows cut at the sheet's lower edge until scrolled" : nil
        }
        switch issue.auditType {
        case .contrast:
            return isUnderABar(element) ? "page content under a bar or off the screen" : nil
        case .dynamicType:
            if element.identifier == "reader.block" { return "the reader's own scale, up to 48 pt (reader review 1)" }
            if element.elementType == .staticText && ["Aa", "A"].contains(element.label) { return "a fixed-size picture of a setting" }
            return nil
        case .textClipped:
            if element.label.hasSuffix("…") && isInTree(element, of: buttons["home.continue"]) {
                return "Home's Continue line, one line on purpose (spec 3.1)"
            }
            let rows = buttons.matching(NSPredicate(format: "identifier == 'favorites.row' OR identifier BEGINSWITH 'search.result.'"))
            if rows.allElementsBoundByIndex.contains(where: { isInTree(element, of: $0) }) {
                return "a favorite's or search result's row, up to four lines on purpose (step 9 review 5)"
            }
            if reviewedClipping.contains("\(TestAids.device) \(size) \(screen): \(element.label)") {
                return "looked at in the screenshot and whole (SweepReviewed.swift)"
            }
            return nil
        case .hitRegion:
            if element.label == "Clear text" && isInTree(element, of: searchFields.firstMatch) {
                return "the system search field's own Clear text button"
            }
            return nil
        case .sufficientElementDescription:
            if element.label.isEmpty && isInTree(element, of: otherElements["SystemInputAssistantView"]) {
                return "the keyboard's empty typing-prediction slots"
            }
            return nil
        default:
            return nil
        }
    }
}

/// A frame of a screenshot as sRGB pixels, four bytes each (the fourth unused).
struct Pixels {
    let width: Int
    let height: Int
    /// Points to pixels, from the image itself.
    let scale: CGFloat
    let rgba: [UInt8]

    init?(_ frame: CGRect, in screenshot: XCUIScreenshot) {
        let image = screenshot.image
        guard let cg = image.cgImage, image.size.width > 0 else { return nil }
        let scale = CGFloat(cg.width) / image.size.width
        let rect = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
            .integral.intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        guard !rect.isEmpty, let crop = cg.cropping(to: rect) else { return nil }
        let w = crop.width, h = crop.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        width = w
        height = h
        self.scale = scale
        rgba = pixels
    }

    /// WCAG's relative luminance of an sRGB color, channels 0 to 255.
    static func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func channel(_ value: Double) -> Double {
            let x = value / 255
            return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}

/// What an audit found, sorted (#719): issues, expected ones with their reasons, and contrast the screenshot
/// overruled. A class, so the audit's handler can add to it.
final class AuditFindings {
    var issues: [String] = []
    var expected: [String] = []
    var overruled: [String] = []

    /// Keeps the three lists in the result bundle.
    func report(to test: XCTestCase, title: String) {
        test.keepList(issues, "\(title) issues", empty: "No issues.")
        test.keepList(expected, "\(title), expected (with the reason)")
        test.keepList(overruled, "\(title), contrast the screenshot overruled")
    }
}

extension XCUIAccessibilityAuditIssue {
    /// The audit's kind of issue, in words.
    var kind: String {
        switch auditType {
        case .contrast: "contrast"
        case .elementDetection: "elementDetection"
        case .hitRegion: "hitRegion"
        case .sufficientElementDescription: "sufficientElementDescription"
        case .dynamicType: "dynamicType"
        case .textClipped: "textClipped"
        case .trait: "trait"
        default: "other (\(auditType.rawValue))"
        }
    }
}

extension XCTestCase {
    /// Runs Apple's accessibility audit on the screen as it is and sorts what it finds into `findings`:
    /// - expected, when `expected` gives a reason;
    /// - a contrast issue on a control that's switched off is left out, as WCAG 1.4.3 leaves it out;
    /// - a contrast issue is measured on a screenshot taken then (AuditRules.contrastOnScreen): at 4.5:1 or more
    ///   the pixels overrule the audit, and it's listed as overruled; below that, or when it can't be measured, it
    ///   stands with its number;
    /// - everything else is an issue.
    /// - when an issue that stands names no element, the screen's accessibility tree is kept too, so a person
    ///   can find it.
    func audit(_ app: XCUIApplication, _ label: String, for types: XCUIAccessibilityAuditType = .all,
               findings: AuditFindings, expected: @escaping (XCUIAccessibilityAuditIssue) -> String?) throws {
        var unnamed = false
        defer {
            if unnamed { keepList([app.debugDescription], "Tree \(label)") }
        }
        try app.performAccessibilityAudit(for: types) { issue in
            let what = app.describe(issue.element)
            if let reason = expected(issue) {
                findings.expected.append("\(label): \(issue.kind) \(what): \(reason)")
                return true
            }
            var measured = ""
            if issue.auditType == .contrast, let element = issue.element {
                if !element.isEnabled {
                    findings.expected.append("\(label): contrast \(what): switched off (WCAG 1.4.3)")
                    return true
                }
                if let ratio = app.contrastOnScreen(of: element, in: app.screenshot()) {
                    let number = String(format: "%.2f", ratio)
                    if ratio >= 4.5 {
                        findings.overruled.append("\(label): \(what) measures \(number):1 on screen")
                        return true
                    }
                    measured = " Measures \(number):1 on screen."
                } else {
                    measured = " Can't be measured on screen."
                }
            }
            findings.issues.append("\(label): \(issue.kind): \(issue.compactDescription). \(what).\(measured)")
            if issue.element == nil { unnamed = true }
            return true
        }
    }
}
