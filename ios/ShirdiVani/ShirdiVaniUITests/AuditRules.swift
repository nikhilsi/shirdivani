import XCTest
import UIKit

/// Rules the accessibility audits share (WalkThroughTests and SweepTests), from AmritBani's AuditRules.swift
/// (Dec 5, #714), adapted for ShirdiVani (#719).
extension XCUIApplication {
    /// The bars page content can pass under: the top bar, and the player and the search field when they sit in the
    /// window's lower half (on the iPad the search field is in the top bar). Only a bar that can be tapped counts, so
    /// the page's player behind an open sheet doesn't hide the sheet's own rows (AmritBani review, Dec 5).
    private var bars: (top: XCUIElement, lower: [XCUIElement]) {
        let window = windows.firstMatch.frame
        let lower = [descendants(matching: .any)["player.bar"], searchFields.firstMatch]
            .filter { $0.exists && $0.frame.minY > window.midY }
        return (navigationBars.firstMatch, lower)
    }

    /// Whether the element is in a bar's own accessibility tree, not just within its frame: a page sentence scrolled
    /// under the player lies within the player's frame but isn't part of it.
    func isOnABar(_ element: XCUIElement) -> Bool {
        let (top, lower) = bars
        return ([top] + lower).contains { bar in
            bar.exists && (element.label.isEmpty
                ? bar.frame.contains(element.frame)
                : bar.descendants(matching: .any).matching(NSPredicate(format: "label == %@", element.label)).firstMatch.exists)
        }
    }

    /// The part of a frame in the clear reading area: on the screen, below the top bar and above the player or the
    /// search field's glass (searchGlassTop).
    func clearPart(of frame: CGRect) -> CGRect {
        let window = windows.firstMatch.frame
        let (top, lower) = bars
        var minY = window.minY, maxY = window.maxY
        if top.exists && top.isHittable { minY = max(minY, top.frame.maxY) }
        for bar in lower where bar.isHittable {
            maxY = min(maxY, bar.elementType == .searchField ? searchGlassTop(bar.frame) : bar.frame.minY)
        }
        guard maxY > minY else { return .null }
        return frame.intersection(CGRect(x: window.minX, y: minY, width: window.width, height: maxY - minY))
    }

    /// The top of the search field's glass as drawn. iOS draws the field's glass pill a few points above and below the
    /// field's own frame (10 at the default text size, 7.7 at XXXL and AX-XL), and the tree has it as the field's
    /// container: (28, 776, 337, 48) around the field's (28, 786, 337, 28) on a 393-by-852-point Simulator, and
    /// (8, 468, 317, 48) around (8, 478, 317, 28) with the keyboard up (Dec 7). Measured from the field's frame, Home's
    /// chapter number "1" at (36, 772.5, 9.7, 18) had 13.5 points in the clear, but its digit starts at 776.3: only its
    /// tip showed, beside the glass's corner, and the rest of what was measured was the card above it and the glass
    /// (4.14:1 in Dusk, where the digit's own color measures 6.5:1). Only the search field: the player is measured by
    /// its frame. The glass is a container as wide as the field, centered on it and at most 12 points taller on each
    /// side, so nothing larger can stand in for it. Without one, the field's own frame, the strict side: so it is with
    /// the keyboard up at AX-XL, where the field's frame, (8, 455, 317, 61), is its glass.
    private func searchGlassTop(_ field: CGRect) -> CGFloat {
        func path(_ node: XCUIElementSnapshot) -> [XCUIElementSnapshot]? {
            if node.elementType == .searchField && node.frame == field { return [node] }
            for child in node.children { if let rest = path(child) { return [node] + rest } }
            return nil
        }
        guard let window = try? windows.firstMatch.snapshot(), let chain = path(window) else { return field.minY }
        let glass = chain.dropLast().reversed().first { container in
            let frame = container.frame, padding = field.minY - frame.minY
            return abs(frame.minX - field.minX) <= 1 && abs(frame.maxX - field.maxX) <= 1
                && abs(frame.midY - field.midY) <= 1 && padding > 0 && padding <= 12
        }
        return glass?.frame.minY ?? field.minY
    }

    /// The part of an element's frame its contrast is measured in: all of it on the screen for anything in a bar's own
    /// tree, only the clear part for page content (a tall paragraph runs on under the bars, test code review S2).
    func measuredFrame(_ element: XCUIElement) -> CGRect {
        isOnABar(element) ? element.frame.intersection(windows.firstMatch.frame) : clearPart(of: element.frame)
    }

    /// Whether the element is page content under a bar or off the screen, which the audit measures against the bar,
    /// with too little of it in the clear to measure: less than 8 points tall. Anything with more in the clear is
    /// measured there (measuredFrame): a tall paragraph running past the edges (test code review S2), a line half
    /// under the top bar, and text drawn just above the search field (S1: a 16-point margin there, for iOS's
    /// scroll-edge fade, had hidden Home's chapter number "1" at 2.86:1). The search field's edge is its glass as drawn,
    /// found in the tree, not a margin (searchGlassTop). An element in a bar's own tree is never skipped.
    func isUnderABar(_ element: XCUIElement) -> Bool {
        if isOnABar(element) { return false }
        let clear = clearPart(of: element.frame)
        return clear.isNull || clear.height < 8
    }

    /// The contrast of the element's text as drawn, from the screenshot, or nil when it can't be measured.
    /// Apple's audit misreads text on iOS 26 see-through glass (AmritBani's Options panel, Dec 5: flagged at what
    /// the pixels show as 5:1 to 14:1), so a contrast issue counts only when this agrees. On the strict side:
    /// only text is measured, never a whole row; for a button, a row or a text read as one with texts inside it,
    /// it's the faintest of the texts inside (test code review S3: Home's combined Continue row was measured whole,
    /// so its dark headline decided). Each is measured in its measuredFrame.
    func contrastOnScreen(of element: XCUIElement, in screenshot: XCUIScreenshot) -> Double? {
        var texts = element.staticTexts.allElementsBoundByIndex.filter { !$0.label.isEmpty }
        if texts.isEmpty && element.elementType == .staticText { texts = [element] }
        // A button whose label is one text has no text inside it to measure: measure the button. A row whose texts
        // are joined into one label (SwiftUI joins them with ", ") isn't one text: measured whole, its darkest text
        // would speak for its faintest, so it can't be measured and the issue stands (ShirdiVani, #719).
        if texts.isEmpty && element.elementType == .button && !element.label.isEmpty && !element.label.contains(", ") {
            texts = [element]
        }
        let ratios = texts.map { textContrast(measuredFrame($0), in: screenshot) }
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
        // pixels that aren't the background reach (at least 20 pixels), so the text's own core decides and a stray
        // pixel doesn't. Counted against the whole frame, a wide button's short word was outnumbered by the page at
        // its card's corners: the iPad's Parayan Start measured 1.09:1, its text 4.39:1 (test code review S3).
        // Grouping the text's colors too misread glass and wide headings (AmritBani's second review and the run after).
        var ratios: [Double] = []
        ratios.reserveCapacity(crop.width * crop.height)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let l = Pixels.luminance(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2]))
            ratios.append((max(l, behind) + 0.05) / (min(l, behind) + 0.05))
        }
        ratios.sort(by: >)
        let notBackground = ratios.count - background.count
        let k = min(ratios.count - 1, max(20, notBackground / 200))
        return ratios[k]
    }

    /// How much of a text in the voice sheet's list shows in the list's visible part: from the list's top down to the
    /// sheet's visible bottom, the lower edge of the list or of the screen if that's higher. Nil for anything not in a
    /// list, or when the list has no height to show anything in (so the rule never applies). On iOS 27 the sheet floats 8
    /// points above the screen's lower edge. On a 393-by-852-point iPhone (the first device run, Dec 6) the half-height
    /// sheet's list ended at 844, and the last row's name, "Om Sai SatCharitra" at 841 to 861, showed 3 points. The audit
    /// flagged its contrast and the pixels measured 841 to 852: the sheet's rounded edge and the dimmed page past it
    /// (1.41 to 1.85:1), not the text.
    func shownInVoiceSheet(_ element: XCUIElement) -> CGFloat? {
        guard let list = collectionViews.allElementsBoundByIndex.first(where: { isInTree(element, of: $0) }) else { return nil }
        let bottom = min(list.frame.maxY, windows.firstMatch.frame.maxY)
        guard bottom > list.frame.minY else { return nil }
        let shown = element.frame.intersection(CGRect(x: element.frame.minX, y: list.frame.minY, width: element.frame.width,
                                                      height: bottom - list.frame.minY))
        return shown.isNull ? 0 : shown.height
    }

    /// Whether the element is the system's own screen title. The app draws its title itself, shrinking to fit
    /// (AppToolbar's screenTitle, from AmritBani), and leaves the system's in place, not drawn, for VoiceOver and the
    /// back button. The audit still measures that one, as cut off or not growing with the text size, though no one
    /// sees it. Narrow: text in a top bar whose label is that bar's own title (any top bar, since a sheet has its
    /// own over the page's).
    func isSystemTitle(_ element: XCUIElement) -> Bool {
        guard element.elementType == .staticText, !element.label.isEmpty else { return false }
        return navigationBars.allElementsBoundByIndex.contains { bar in
            element.label == bar.identifier && bar.frame.insetBy(dx: -1, dy: -1).contains(element.frame)
        }
    }

    /// Whether a looked-at list (SweepReviewed.swift) has this flag. An entry ending in "*" matches by its start, for
    /// a label with a number in it that changes from run to run (Downloads' free space). Not "…", which ends real
    /// labels such as Home's Continue line.
    func isReviewed(_ list: Set<String>, _ key: String) -> Bool {
        list.contains(key) || list.contains { $0.hasSuffix("*") && key.hasPrefix(String($0.dropLast())) }
    }

    /// The height of a line of a favorite's or search result's sentence (the body text style in the serif design) at
    /// a sweep's text size, from the same fonts the app uses on this device.
    static func sentenceLineHeight(_ size: String) -> CGFloat {
        let category: UIContentSizeCategory = ["XXXL": .extraExtraExtraLarge, "AX-XL": .accessibilityExtraLarge][size] ?? .large
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
        let serif = body.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: 0) } ?? body
        return serif.lineHeight
    }

    /// Whether the element is in the container's accessibility tree. Not by frame, as AmritBani's isInside went: a
    /// tall paragraph's frame reaches down under the player, so by frame the player's own labels counted as the
    /// reader's (first audit run, Dec 5).
    /// `sameLabel: false` matches by frame alone, for the player's times, whose labels change every second while the
    /// audit looks (a time's flag at "-12:27" was no longer found by its label, Dec 6).
    func isInTree(_ element: XCUIElement, of container: XCUIElement, sameLabel: Bool = true) -> Bool {
        container.exists && container.descendants(matching: element.elementType).allElementsBoundByIndex
            .contains { $0.frame == element.frame && (!sameLabel || $0.label == element.label) }
    }

    /// The words of the screen's list's first row that reaches below the window's top, or nil without a list or
    /// words. A different row there after an audit means the audit moved the list by a row or more (the review of the
    /// second look: a frame compared to the point would have counted a 1-point shift as a move).
    var listTopRow: String? {
        let top = windows.firstMatch.frame.minY
        guard let row = collectionViews.firstMatch.cells.allElementsBoundByIndex.first(where: { $0.frame.maxY > top }) else { return nil }
        let text = row.staticTexts.firstMatch
        return text.exists ? text.label : nil
    }

    /// Whether a label is a clock, as the player's times are: "1:07", "-12:27", "1:02:03".
    func isClock(_ label: String) -> Bool {
        label.range(of: #"^-?\d+(:\d\d)+$"#, options: .regularExpression) != nil
    }

    /// The issues expected on any screen, each with its reason (#719), or nil. Narrow on purpose: each names its
    /// element or its area. Never widen one to turn a run green; find the cause first. `screen` and `size` name the
    /// screen for the looked-at list (SweepReviewed.swift); the sweep's second look after a swipe up is
    /// "<screen> (scrolled)".
    /// - Contrast on page content under the top bar, the search field's glass or the player, or off the screen, with
    ///   less than 8 points of it in the clear (isUnderABar), which the audit measures against the bar. Any text with
    ///   more in the clear is measured there, and anything in a bar's own tree is always checked.
    /// - The reader's text (test name "reader.block") grows with the iPhone's text size through the app's own
    ///   scale (ContentView's dynamicTypeScale), up to 48 points so the largest sizes still draw (reader review
    ///   finding 1). The audit can't see that scale. SweepTests.testSweep checks that it grows.
    /// - The player stops growing at the first accessibility text size, on purpose, so the page keeps room to read
    ///   (as AmritBani's, #714): "partially unsupported" in the player's own tree.
    /// - In Settings, the theme samples ("Aa") and the small and large letters at the ends of the text size slider
    ///   ("A") are pictures of a setting, drawn at a fixed size.
    /// - Home's Continue line shows the first words of the sentence on one line, on purpose (spec 3.1).
    /// - A favorite's or a search result's sentence stops at four lines, on purpose; the whole sentence is a tap
    ///   away (step 9 review finding 5). Only a sentence that really reaches four lines, by its height in lines of
    ///   its font at that text size (test code review S4: the rule let whole two-line sentences through).
    /// - The voice sheet cuts its rows off at its lower edge until they're scrolled up; the audit flags them without
    ///   naming one (as AmritBani's Options panel, Dec 5). Only while a row of the sheet's list does cross the
    ///   screen's lower edge. The same sheet with a family voice (#694) too, on its first look and its second at
    ///   AX-XL: on the second, the audit scrolled the list back up while it looked and left a row across the edge
    ///   (Dec 6, iPhone 17, its picture kept).
    /// - Contrast on a text in the voice sheet's list with less than 8 points of it showing between the list's top and
    ///   the sheet's visible bottom (shownInVoiceSheet), the same 8 points as under a bar: the pixels measured there are
    ///   the sheet's edge and the page past it. Only on the voice sheet, only contrast. A text with 8 points or more
    ///   showing is measured.
    /// - On the sweep's second look at Home (as used, and on a first launch), the audit scrolls Home's list on by
    ///   itself while it looks and flags text cut off without naming any (Dec 6, both Simulators: the list stood still
    ///   for 12 seconds after the swipe, then moved six or seven rows during the audit, about 850 points on the iPad;
    ///   at the top of the list or at its end it doesn't move, and nothing is flagged). Only on those two second
    ///   looks, and only when a different row is at the top of the list than when the audit began: `listBefore` is
    ///   the row that was there (listTopRow). The screen as it is then is kept ("Flagged: ...: no element", audit).
    /// - Cut-off flags a person has looked at, in the flag's picture or the screenshot, and found whole
    ///   (SweepReviewed.swift).
    /// - "Partially unsupported" Dynamic Type flags on a list's rows and notes that a person has looked at in the
    ///   sweep's screenshots and found grown (SweepReviewed.swift). The audit raises the text size in the running app
    ///   and loses track of a List's lower rows as they move (#719, Dec 6).
    /// - The system's own controls, which the app neither draws nor sizes: the search field's Clear text button,
    ///   and the keyboard's empty typing-prediction slots.
    /// - The system's screen title, kept in place but not drawn, under the app's own (isSystemTitle).
    func expectedReason(_ issue: XCUIAccessibilityAuditIssue, screen: String, size: String, listBefore: String? = nil) -> String? {
        guard let element = issue.element else {
            guard issue.auditType == .textClipped else { return nil }
            if ["Voice sheet", "Voice sheet, family voice", "Voice sheet, family voice (scrolled)"].contains(screen) {
                let edge = windows.firstMatch.frame.maxY
                let cut = collectionViews.cells.allElementsBoundByIndex.contains { $0.frame.minY < edge - 1 && $0.frame.maxY > edge + 1 }
                return cut ? "rows cut at the sheet's lower edge until scrolled (a row crosses it)" : nil
            }
            if ["Home (scrolled)", "Home, first launch (scrolled)"].contains(screen),
               let before = listBefore, let now = listTopRow, now != before {
                return "Home's list scrolled on by the audit itself while it looked (from \"\(before)\" to \"\(now)\" at the top)"
            }
            return nil
        }
        switch issue.auditType {
        case .contrast:
            if isUnderABar(element) { return "page content under a bar or off the screen" }
            if screen == "Voice sheet", let shown = shownInVoiceSheet(element), shown < 8 {
                return "a voice sheet row below the sheet's visible bottom, \(String(format: "%.1f", shown)) points of it showing: "
                    + "the pixels there are the sheet's edge, not the text"
            }
            return nil
        case .dynamicType:
            if isSystemTitle(element) { return "the system's title, kept but not drawn under the app's own (screenTitle)" }
            if element.identifier == "reader.block" { return "the reader's own scale, up to 48 pt (reader review 1)" }
            if issue.compactDescription.contains("partially")
                && isInTree(element, of: descendants(matching: .any)["player.bar"], sameLabel: !isClock(element.label)) {
                return "the player stops growing at the first accessibility size, on purpose (AmritBani #714)"
            }
            if issue.compactDescription.contains("partially") && isReviewed(reviewedDynamicType, "\(TestAids.device) \(screen): \(element.label)") {
                return "a list's text looked at in the sweep's screenshots and grown at XXXL and AX-XL (SweepReviewed.swift)"
            }
            if screen == "Settings" && element.elementType == .staticText && ["Aa", "A"].contains(element.label) {
                return "a fixed-size picture of a setting"
            }
            return nil
        case .textClipped:
            if isSystemTitle(element) { return "the system's title, kept but not drawn under the app's own (screenTitle)" }
            if element.label.hasSuffix("…") && isInTree(element, of: buttons["home.continue"]) {
                return "Home's Continue line, one line on purpose (spec 3.1)"
            }
            let rows = buttons.matching(NSPredicate(format: "identifier == 'favorites.row' OR identifier BEGINSWITH 'search.result.'"))
            if rows.allElementsBoundByIndex.contains(where: { isInTree(element, of: $0) }) {
                let lines = element.frame.height / Self.sentenceLineHeight(size)
                if lines >= 3.5 {
                    return "a favorite's or search result's sentence at four lines (\(String(format: "%.1f", lines)) by height), on purpose (step 9 review 5)"
                }
            }
            if isReviewed(reviewedClipping, "\(TestAids.device) \(size) \(screen): \(element.label)") {
                return "looked at and whole (SweepReviewed.swift)"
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
    /// - each text flagged as cut off is kept as its own picture ("Flagged: <label>: <its label>"), taken while the
    ///   audit looks, so a person can see whether it's whole. A crop of the screenshot taken before the audit can show
    ///   the wrong spot, since the audit itself can move the page (AmritBani's sweep, Dec 6; here on Settings' second
    ///   look the audit scrolled back up to the themes it flagged). Not the system's title, which is never drawn
    ///   (isSystemTitle), nor an element off the screen. A cut-off flag with no element keeps the whole screen as it
    ///   is then, once an audit ("Flagged: <label>: no element"), so one passed as expected still leaves a picture.
    func audit(_ app: XCUIApplication, _ label: String, for types: XCUIAccessibilityAuditType = .all,
               findings: AuditFindings, expected: @escaping (XCUIAccessibilityAuditIssue) -> String?) throws {
        var unnamed = false
        var screenKept = false
        defer {
            if unnamed { keepList([app.debugDescription], "Tree \(label)") }
        }
        func keepPicture(_ shot: XCUIScreenshot, _ name: String) {
            let picture = XCTAttachment(screenshot: shot)
            picture.name = name
            picture.lifetime = .keepAlways
            add(picture)
        }
        try app.performAccessibilityAudit(for: types) { issue in
            if issue.auditType == .textClipped {
                if let element = issue.element {
                    if element.exists && element.frame.intersects(app.windows.firstMatch.frame) && !app.isSystemTitle(element) {
                        keepPicture(element.screenshot(), "Flagged: \(label): \(element.label)")
                    }
                } else if !screenKept {
                    screenKept = true
                    keepPicture(app.screenshot(), "Flagged: \(label): no element")
                }
            }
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
