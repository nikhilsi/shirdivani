import SwiftUI

/// The prose reader (spec 3.2, 3.4). A chapter's units are drawn in the book's blocks: the title, the summary,
/// story headings, paragraphs of flowing sentences, notes and the closing line (ReaderLogic).
///
/// - The unit being read (NowReading) is highlighted. A sentence gets the theme's highlight behind it and an
///   underline in the bar color, and its block gets a bar in the margin, so the highlight doesn't rely on color
///   alone even inside a paragraph taller than the screen (reader review finding 2).
/// - Inside the lit sentence the word being read is lit too, in the page color on the bar color, when the recording
///   has word times for it and Settings' Highlight each word is on (#716, from AmritBani #673). Each piece of a
///   paragraph is its own view (FlowingPiece), and only the piece holding the lit sentence reads the lit word, so a
///   new word redraws that piece, not the chapter.
/// - Follow keeps the highlighted unit in view. It jumps instead of gliding under Reduce Motion. Follow off stops
///   the highlight too, not only the page moving; turning it back on goes straight to the sentence being read, into
///   the chapter the play has moved on to if it left this one meanwhile (AmritBani #712; #717). Opening the chapter
///   playing still goes to where it's at, with nothing lit.
/// - When the player sets a "play from here" hook, every sentence is a link to itself, so a tap gives its ID.
/// - Reading without audio moves the Continue place, when leaving the chapter or the app: the first unit at or
///   below the top of the reading area. A chapter opened at the Continue place scrolls to it.
/// - The player bar sits at the bottom when the chapter has a recording (step 5). When the player moves on to
///   the next chapter and Follow is on, the screen moves with it; when the listener moves it (Next, Previous,
///   the lock screen), the screen follows even with Follow off. When another chapter plays, a strip says so,
///   with Pause (player review finding 2).
/// - While this chapter's recording plays, the screen stays awake (finding 3).
/// - Touch and hold a paragraph to keep one of its sentences in Favorites or share it as a card (spec 3.7). A
///   paragraph runs to 120 words on average and some to 900, too long for a card, so the menu lists its sentences.
/// - Opened at a favorite or a search result, the unit is marked: a soft tint behind it (the theme's markedColor,
///   softer than the highlight), an underline and a thin mark in the margin. It opens about a third of the way down
///   the page, where Follow keeps the sentence being read, and goes back there when the text flows again (the device
///   turns, the text size changes), until the page has been scrolled (`landMarked`). Phone test T20: a thin underline a line under the top bar was hard to find in a
///   long paragraph. Lit by the player, it shows the highlight instead. This screen's own play ends
///   the mark. Follow holds still until this screen starts or taps a play (`startedHere`, like AmritBani's
///   holdFollow), so a chapter playing elsewhere, or another favorite's or a random passage's play of this same
///   chapter, doesn't pull the page away (AmritBani review finding 15; step 9 review finding 2). Its Play plays from
///   the favorite's sentence (finding 3).
struct ChapterView: View {
    /// The chapter the screen was opened on. The screen moves on with the player (`followed`).
    let key: String
    let dataService: DataService
    let theme: AppTheme
    let settings: AppSettings
    let nowReading: NowReading
    let playback: PlaybackService
    /// The place this screen reads and writes: Continue for daily reading, a parayan's own place for a parayan
    /// day, none for a random passage (spec 3.4, 3.5, 3.6).
    var placeTarget: PlaybackLogic.PlaceTarget = .continueReading
    /// Where to open when it isn't at a place: a random passage opens at the paragraph it plays, Follow on or off
    /// (spec 3.6).
    var startUnit: String? = nil
    /// A favorite opened here: marked until this screen's own play starts (spec 3.7).
    var markUnit: String? = nil

    @AppStorage("followAlong") private var follow = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The blocks' frames on screen. A plain class, so scrolling updates it without redrawing the reader.
    @State private var frames = FrameStore()
    /// The top of the screen right after the chapter opened, fresh or at the Continue place. If it hasn't moved
    /// when the reader closes, the place is kept as it was: just opening a chapter doesn't move Continue, and a
    /// tall paragraph doesn't walk the place back a little each time (reader review finding 3).
    @State private var openedAt: String?
    /// True until that opening position is recorded. Leaving before then (before the first scroll lands) keeps
    /// the place too.
    @State private var opening = true
    /// The reading area's width, for cutting long paragraphs into pieces (reader review finding 1).
    @State private var readingWidth: Double = 360
    /// The chapter the player moved on to while this screen followed it (spec 3.3: a chapter plays into the next).
    @State private var followed: String?
    /// The play left this chapter for the next while Follow was off, so the screen stayed. Turning Follow on goes
    /// to the chapter playing (#717; AmritBani's Follow review finding 1).
    @State private var leftBehind = false
    /// This screen's hold on the screen staying awake (ScreenAwake).
    @State private var awakeHolder = UUID()
    /// A sentence being shared (the share sheet).
    @State private var sharing: ShareItem?
    /// Family voices (#694): the Add a family voice sheet, for this chapter.
    @State private var addingFamilyVoice = false
    /// On a favorite's screen: this screen has started or tapped a play (Play, Start over, a sentence). Until then a
    /// play of this chapter for no place (another favorite's, a random passage's) isn't this screen's (step 9 review
    /// finding 2). Other screens own any play that `isLoaded` says is theirs.
    @State private var startedHere = false

    /// The chapter on screen.
    private var shown: String { followed ?? key }

    static let viewport = "reader.viewport"

    /// The unit lit in this chapter by the player, Follow on or off. The place-saving rule and the Follow switch's
    /// own bar go by this, so Follow off changes only what's drawn (#717).
    private var playerLit: String? { nowReading.chapter == shown ? nowReading.unit : nil }
    /// The unit drawn as being read: the player's lit unit, only while Follow is on. Follow off stops the highlight
    /// too, not only the page moving (Nikhil, Dec 5; AmritBani #712; #717).
    private var lit: String? { follow ? playerLit : nil }
    /// The unit playing in this chapter, lit or not: Follow keeps it in view (player review finding 7). The
    /// highlight still comes only from `lit`.
    private var followUnit: String? { nowReading.chapter == shown ? (nowReading.playing ?? nowReading.unit) : nil }
    /// The recording's first unit, while this chapter's play is loaded and nothing plays yet: Om Sai's own prayer
    /// runs 40 s into chapter 8 before its title. Follow turned on then goes there, as AmritBani's does (its #712
    /// review, finding 2; this app's #716 and #717 review, finding 4). Nil once the play has ended.
    private var firstTimedUnit: String? {
        playback.now?.key == shown && !playback.finished ? playback.entries.first?.id : nil
    }
    /// The play loaded is this screen's own: this chapter, this screen's place, not finished (parayan review
    /// finding 1). A Continue play paused in a chapter isn't a parayan day's play of it, nor the reverse.
    private var isLoaded: Bool { ownsPlays && playback.isLoaded(shown, target: placeTarget) }
    /// Whether a loaded play can be this screen's: always, except on a favorite's screen before it starts a play.
    private var ownsPlays: Bool { markUnit == nil || startedHere }
    /// Another play is playing, of another chapter or of this one for another place (the strip says which and
    /// offers to pause it).
    private var otherPlaying: Bool { playback.isPlaying && !isLoaded }
    private var keepAwake: Bool { isLoaded && playback.isPlaying }
    /// The favorite opened here, until this screen's own play starts.
    private var marked: String? { isLoaded ? nil : markUnit }
    /// Follow keeps the playing unit in view: any play of this chapter on a screen opened from the list or Continue;
    /// on a screen opened at a passage or a favorite, only its own play, so another play holds still (finding 15).
    private var followsPlay: Bool { startUnit == nil || isLoaded }
    /// The text size, capped so the largest accessibility sizes still draw and words don't break (finding 1).
    private var size: CGFloat { CGFloat(ReaderLogic.readerFontSize(settings.scaledFontSize)) }

    var body: some View {
        Group {
            if let chapter = dataService.chapter(key: shown) {
                reader(chapter, blocks: ReaderLogic.blocks(chapter))
                    .id(shown)          // a new chapter gets a fresh reader, which opens at its top or its lit unit
            } else {
                Text("This chapter couldn't be read.")
                    .foregroundStyle(theme.secondaryTextColor)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.backgroundColor)
        .screenTitle(dataService.summary(key: shown)?.chapterLine ?? "", theme: theme)    // shrinks to fit (#719)
        .onChange(of: playback.now?.key) { old, new in
            // This screen's play went on to the next chapter while this one was on screen: follow it. Another
            // play (Continue's, under a parayan day's screen) doesn't take this screen along (finding 1).
            if ownsPlays, let old, old == shown, let new, new != shown, playback.isLoaded(new, target: placeTarget) {
                if follow { followed = new } else { leftBehind = true }
            }
            if new == shown { leftBehind = false }
        }
        .onChange(of: follow) { _, on in
            // Follow back on after the play moved on with Follow off: go to the chapter playing (#717). Its fresh
            // reader opens at the sentence being read.
            guard on, leftBehind else { return }
            leftBehind = false
            if ownsPlays, let now = playback.now?.key, now != shown, playback.isLoaded(now, target: placeTarget) {
                followed = now
            }
        }
        .onChange(of: playback.jumps) { _, _ in
            // The listener moved this screen's play from this chapter (Next, Previous, the lock screen): follow it
            // even with Follow off (AmritBani sets finding 5; player review finding 2).
            if ownsPlays, playback.jumpedFrom == shown, let new = playback.now?.key, new != shown,
               playback.isLoaded(new, target: placeTarget) { followed = new }
        }
        .sheet(item: $sharing) { ShareSheet(item: $0) }
        .sheet(isPresented: $addingFamilyVoice) {
            AddFamilyVoiceView(key: shown, dataService: dataService, playback: playback, settings: settings, theme: theme)
        }
        #if DEBUG
        .onAppear {
            // Test aid: "-SVOpen addFamilyVoice:<key>" or "familyRecord:<key>" opens Add a family voice over the chapter,
            // at its first step or at the recording step (AddFamilyVoiceView), for the sweeps.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-SVOpen"), i + 1 < args.count,
               ["addFamilyVoice:", "familyRecord:"].contains(where: { args[i + 1] == $0 + key }) {
                addingFamilyVoice = true
            }
        }
        #endif
        .onChange(of: keepAwake) { _, awake in ScreenAwake.set(awake, for: awakeHolder) }
        .onAppear { ScreenAwake.set(keepAwake, for: awakeHolder) }
        .onDisappear { ScreenAwake.set(false, for: awakeHolder) }
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private func reader(_ chapter: Chapter, blocks: [ReaderBlock]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                // A plain VStack, not a lazy one: a chapter is at most a few hundred units, and a lazy stack
                // guesses the heights of rows it hasn't drawn, so a jump far down a long chapter (Follow, or
                // opening at the Continue place) landed short on the simulator (chapter 2, Dec 1). With every
                // block laid out, the jump is exact and every block's frame is known.
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(blocks) { block in
                        blockView(block, chapter: chapter)
                            .id(block.index)
                            .onGeometryChange(for: BlockFrame.self) { geo in
                                let f = geo.frame(in: .named(Self.viewport))
                                return BlockFrame(top: f.minY, bottom: f.maxY)
                            } action: { frame in
                                frames.frames[block.index] = frame
                            }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.viewport)) } action: { frame in
                    // The text flowed again: the device turned, the iPad's window changed size, or the text size
                    // changed. The page keeps its offset in points, not its place. The first device run (Dec 6) opened
                    // 23.32 on its side, the phone turned upright two seconds after it landed, and it went 6,500 points
                    // down. So the marked unit lands again, unless the reader has scrolled since it last landed. A
                    // newer change takes over from a landing still under way (the device run review, finding 1).
                    if frames.contentMoved(to: frame), let unit = marked, frames.landing > 0, !frames.scrolledSinceLanding {
                        landMarked(proxy, blocks: blocks, unit: unit, after: Self.settle)
                    }
                }
            }
            .coordinateSpace(.named(Self.viewport))
            .onGeometryChange(for: Double.self) { $0.size.height } action: { frames.screenHeight = $0 }
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width in
                // The text's width: the stack's and each block's padding come off.
                let w = max(200, width - 32)
                if abs(w - readingWidth) > 1 { readingWidth = w }
            }
            .environment(\.openURL, OpenURLAction { url in
                guard let id = ReaderLogic.unitID(from: url) else { return .systemAction }
                startedHere = true
                if markUnit != nil { playback.endPassageStop() }    // a favorite's tap is its own play (spec 3.6)
                nowReading.playFrom?(shown, id, placeTarget)
                return .handled
            })
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    if otherPlaying {
                        PlayingElsewhereStrip(playback: playback, theme: theme, onGoTo: { followed = $0 == key ? nil : $0 })
                    }
                    if playback.canPlay(shown) {
                        PlayerBar(playback: playback, theme: theme, isLoaded: isLoaded,
                                  voice: playback.chosenVoice?.name ?? playback.voiceName(for: shown),
                                  fallback: playback.fallbackNote(for: shown),
                                  continueLine: isLoaded ? nil : continueLine(chapter),
                                  onPlay: { play() },
                                  onStartOver: {
                                      startedHere = true
                                      playback.startOver(shown, target: placeTarget)
                                  },
                                  follow: $follow,
                                  offersFamilyVoice: playback.family.isOffered,
                                  addFamilyVoice: $addingFamilyVoice)
                    } else if playerLit != nil {
                        // The player's lit unit, not the drawn one: with Follow off nothing is drawn lit, and the
                        // switch must stay to turn Follow back on (#717).
                        followBar
                    }
                }
            }
            .onAppear { open(proxy, chapter: chapter, blocks: blocks) }
            .onChange(of: followUnit) { _, id in
                if follow, followsPlay { keepInView(proxy, blocks: blocks, unit: id, animated: true) }
            }
            .onChange(of: follow) { _, on in
                if on, followsPlay { keepInView(proxy, blocks: blocks, unit: followUnit ?? firstTimedUnit, animated: true) }
            }
            .onDisappear { savePlace(chapter: chapter, blocks: blocks) }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { savePlace(chapter: chapter, blocks: blocks) }
            }
        }
    }

    // MARK: Blocks

    @ViewBuilder
    private func blockView(_ block: ReaderBlock, chapter: Chapter) -> some View {
        let isLit = lit.map(block.contains) ?? false
        let isMarked = !isLit && (marked.map(block.contains) ?? false)
        content(block, chapter: chapter)
            .frame(maxWidth: .infinity, alignment: block.kind == .title || block.kind == .closing ? .center : .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(isLit && !block.flows ? theme.highlightColor : Color.clear))
            .overlay(alignment: .leading) {
                // The block being read gets the bar; a favorite opened here, AmritBani's thinner mark.
                if isLit || isMarked {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isLit ? theme.highlightBarColor : theme.secondaryTextColor)
                        .frame(width: isLit ? 4 : 2)
                        .padding(.vertical, 6)
                }
            }
            // Selected means "being read"; a favorite opened here has only its mark (step 9 review finding 8).
            .accessibilityAddTraits(isLit ? .isSelected : [])
            .accessibilityIdentifier("reader.block")         // for the UI tests (#719)
            #if DEBUG
            // For the UI tests, which unit is lit or marked: the lit sentence is a run inside the paragraph, so the
            // block's trait alone doesn't say which (#719). Debug builds only, so VoiceOver never reads an ID.
            .accessibilityValue(isLit ? "lit \(lit ?? "")" : isMarked ? "marked \(marked ?? "")" : "")
            #endif
            .modifier(SentenceMenu(units: block.units.filter { FavoritesLogic.canKeep($0.kind) }, chapterLine: chapter.chapterLine,
                                   settings: settings, theme: theme, fontSize: size, sharing: $sharing))
    }

    @ViewBuilder
    private func content(_ block: ReaderBlock, chapter: Chapter) -> some View {
        switch block.kind {
        case .title:
            VStack(spacing: 6) {
                Text(verbatim: chapter.chapterLine)
                    .font(.system(size: size * 1.3, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.primaryTextColor)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: chapter.title)
                    .font(.system(size: size * 0.9, design: .serif))
                    .foregroundStyle(theme.secondaryTextColor)
            }
            .multilineTextAlignment(.center)
        case .summary:
            // The page joins the summary's stories with "--"; each goes on its own line.
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines(block).enumerated()), id: \.offset) { _, line in
                    Text(markable(line.words, unit: line.unit))
                        .font(.system(size: size * 0.85, design: .serif).italic())
                        .foregroundStyle(lit.map(block.contains) == true ? theme.primaryTextColor : theme.secondaryTextColor)
                }
            }
        case .heading:
            Text(headingWords(block))
                .font(.system(size: size * 1.05, weight: .semibold, design: .serif))
                .foregroundStyle(theme.primaryTextColor)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 6)
        case .closing:
            VStack(spacing: 2) {
                ForEach(Array(lines(block).enumerated()), id: \.offset) { _, line in
                    Text(markable(line.words, unit: line.unit))
                }
            }
            .font(.system(size: size * 0.9, design: .serif).italic())
            .foregroundStyle(lit.map(block.contains) == true ? theme.primaryTextColor : theme.secondaryTextColor)
            .multilineTextAlignment(.center)
            .padding(.top, 6)
        case .note:
            flowing(block, color: theme.secondaryTextColor, fontSize: size * 0.8, lineSpacing: size * 0.15)
        case .sentence:
            flowing(block, color: theme.primaryTextColor, fontSize: size, lineSpacing: size * 0.2)
        }
    }

    /// A summary's or closing line's parts, each on its own line, with its unit.
    private func lines(_ block: ReaderBlock) -> [(unit: TextUnit, words: String)] {
        block.units.flatMap { unit in unit.parts.map { (unit, $0) } }
    }

    /// A heading block's words, as they read.
    private func headingWords(_ block: ReaderBlock) -> AttributedString {
        block.units.enumerated().reduce(into: AttributedString()) { text, item in
            if item.offset > 0 { text += AttributedString(" ") }
            text += markable(item.element.text, unit: item.element)
        }
    }

    /// A heading's, summary's or closing line's words. When they're the favorite or search result opened here, they
    /// look as a marked sentence does (FlowingPiece): the marked tint behind them, the primary text color and the
    /// accent's underline (search review, item 10; phone test T20). Being read, the block's highlight shows instead.
    private func markable(_ words: String, unit: TextUnit) -> AttributedString {
        var text = AttributedString(words)
        if unit.id == marked, unit.id != lit {
            text.backgroundColor = theme.markedColor
            text.foregroundColor = theme.primaryTextColor
            text.underlineStyle = Text.LineStyle(pattern: .solid, color: theme.accentColor)
        }
        return text
    }

    /// A paragraph's sentences as flowing text. A long paragraph is cut into a few text views of whole
    /// sentences, stacked with the paragraph's own line gap, so it still reads as one paragraph: one text view
    /// that tall drew blank at the largest sizes (reader review finding 1). At the default size most
    /// paragraphs are a single piece.
    private func flowing(_ block: ReaderBlock, color: Color, fontSize: CGFloat, lineSpacing: CGFloat) -> some View {
        let budget = ReaderLogic.chunkBudget(fontSize: Double(fontSize), width: readingWidth)
        let pieces = ReaderLogic.chunks(block.units, budget: budget)
        return VStack(alignment: .leading, spacing: lineSpacing) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, units in
                FlowingPiece(units: units, color: color, fontSize: fontSize, lineSpacing: lineSpacing, lit: lit,
                             marked: marked, theme: theme, links: nowReading.canPlayFrom,
                             showsWord: settings.highlightWords, nowReading: nowReading, frames: frames)
            }
        }
    }

    /// Play on this screen's bar when its play isn't loaded. On a favorite's screen, before its own play starts, it
    /// plays from the favorite's sentence (or the next lit one), not from the chapter's title (step 9 review finding 3).
    private func play() {
        if markUnit != nil { playback.endPassageStop() }        // a favorite's play is its own (spec 3.6)
        if let markUnit, !startedHere, shown == key {
            startedHere = true
            playback.play(chapter: shown, fromUnit: markUnit, target: placeTarget)
        } else {
            startedHere = true
            playback.playChapter(shown, target: placeTarget)
        }
    }

    /// The saved place's first words, when this screen's place is in this chapter (the player bar offers it).
    private func continueLine(_ chapter: Chapter) -> String? {
        guard let place = settings.place(for: placeTarget), place.chapter == shown,
              let unit = chapter.units.first(where: { $0.id == place.unit }) else { return nil }
        return ReaderLogic.continueWords(unit) ?? chapter.title
    }

    /// The Follow switch, for a chapter with no recording while something in it is lit (the debug highlight).
    /// A chapter with a recording has the player bar, which carries Follow.
    private var followBar: some View {
        HStack {
            Spacer()
            Button { follow.toggle() } label: {
                // At the accessibility text sizes the icon alone, as on AmritBani's player bar.
                if typeSize.isAccessibilitySize {
                    Image(systemName: follow ? "checkmark.circle.fill" : "circle")
                } else {
                    Label("Follow", systemImage: follow ? "checkmark.circle.fill" : "circle")
                        .font(.caption)
                }
            }
            .accessibilityLabel("Follow along")
            .accessibilityValue(follow ? "On" : "Off")
            .accessibilityIdentifier("player.follow")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(theme.cardBackgroundColor)
    }

    // MARK: Scrolling and the place

    /// Scrolls the unit into view. The callers decide when: Follow on for the play moving, and once on opening even
    /// with Follow off (`open`).
    private func keepInView(_ proxy: ScrollViewProxy, blocks: [ReaderBlock], unit: String?, animated: Bool) {
        guard let unit, let block = ReaderLogic.block(of: unit, in: blocks) else { return }
        let anchor = scrollAnchor(unit, in: block, target: Self.followTarget)
        withAnimation(animated && !reduceMotion ? .easeInOut(duration: 0.35) : nil) {
            proxy.scrollTo(block.index, anchor: anchor)
        }
    }

    /// Where to scroll so the unit's start sits at `target` of the screen (ReaderLogic.anchor). `inRange: false` is for
    /// a unit opened marked. It then reaches the target near the top of a tall paragraph too. The marked unit's start
    /// is where its text put it, once that's measured (FrameStore.markedStart); any other unit's, and the marked one's
    /// before then, is estimated by characters (and with `measured: false`, the test aid in landMarked).
    private func scrollAnchor(_ unit: String, in block: ReaderBlock, target: Double, inRange: Bool = true,
                              measured: Bool = true) -> UnitPoint {
        let f = frames.frames[block.index]
        let start = (measured && unit == marked ? frames.markedStart(in: f) : nil) ?? ReaderLogic.position(of: unit, in: block, at: .start)
        let y = ReaderLogic.anchor(start: start, blockHeight: f.map { $0.bottom - $0.top }, screenHeight: frames.screenHeight,
                                   target: target, inRange: inRange)
        return UnitPoint(x: 0.5, y: y)
    }

    /// Where Follow keeps the sentence being read and where a unit opened marked lands: its start a third of the way
    /// down the page.
    private static let followTarget = 1.0 / 3

    /// Scrolling waits a moment after the chapter appears: a scroll sent while the screen is still being pushed
    /// lands before the page has its size and does nothing (checked on the simulator, Dec 1).
    private static let settle: TimeInterval = 0.25

    private func open(_ proxy: ScrollViewProxy, chapter: Chapter, blocks: [ReaderBlock]) {
        opening = true
        // A random passage's paragraph, when it's in this chapter (not in the next one the screen followed into).
        // With Follow on, Follow finds it (it's the unit playing at first), and keeps finding the unit playing later.
        // A chapter whose play is loaded opens at the unit playing even with Follow off, with nothing lit: opening
        // shows where it's at, which is also the saved place, as in AmritBani (its #712 review, nit 5; this app's
        // #716 and #717 review, finding 2).
        let passage = startUnit.flatMap { u in chapter.units.contains { $0.id == u } ? u : nil }
        if followUnit != nil, (follow && followsPlay) || passage == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle) {
                keepInView(proxy, blocks: blocks, unit: followUnit, animated: false)
            }
            return
        }
        let start = passage ?? ReaderLogic.startUnit(for: settings.place(for: placeTarget), in: chapter)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle) {
            if let start, start == markUnit {
                landMarked(proxy, blocks: blocks, unit: start, after: 0)
            } else if let start, let block = ReaderLogic.block(of: start, in: blocks) {
                // A place or a random passage's paragraph opens near the top. More of what follows shows that way.
                let target = ReaderLogic.openTarget(fontSize: Double(size), screenHeight: frames.screenHeight)
                proxy.scrollTo(block.index, anchor: scrollAnchor(start, in: block, target: target))
            }
            // Record where the chapter opened, fresh or at the place, once the scroll has landed (finding 3).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                openedAt = frames.signature()
                opening = false
            }
        }
    }

    /// A unit opened marked sits where Follow keeps the sentence being read: its start a third of the way down. That's
    /// well inside the page, with lines before it in view. Phone test T20: a line under the top bar, it was hard to find.
    ///
    /// A sentence's start in its paragraph is where its text put it (FrameStore.markedY), so it lands there even deep
    /// in a paragraph many screens tall. Estimated by characters, 26.60 landed 5% down at AX-XL on a 393-point iPhone,
    /// its start 155 points off (the first device run, Dec 6). Once the page has settled, where it really is is
    /// checked, and a miss of more than a line is landed again, once: a page laid out late, or a first scroll made
    /// before the text's layout was in, still gets there, and one that landed right doesn't move. Where the page was
    /// left is noted, so the text flowing again can bring the unit back (`reader`).
    ///
    /// Each landing has a number. A newer one takes over, and every step of an older one stops, as does a landing whose
    /// mark has ended: a second turn while a landing was under way had been dropped, and the unit went 6,600 points
    /// down after all (the device run review, finding 1).
    private func landMarked(_ proxy: ScrollViewProxy, blocks: [ReaderBlock], unit: String, after delay: TimeInterval) {
        guard let block = ReaderLogic.block(of: unit, in: blocks) else { return }
        frames.landing += 1
        let landing = frames.landing
        frames.landed = nil
        frames.scrolledSinceLanding = false
        func current() -> Bool { frames.landing == landing && marked == unit }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard current() else { return }
            proxy.scrollTo(block.index, anchor: scrollAnchor(unit, in: block, target: Self.followTarget, inRange: false,
                                                             measured: !Self.landsByEstimate))
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.check) {
                guard current() else { return }
                if let y = markedTop(unit, in: block), let v = frames.screenHeight,
                   ReaderLogic.missed(y: y, screenHeight: v, target: Self.followTarget, line: Double(size) * 1.4) {
                    proxy.scrollTo(block.index, anchor: scrollAnchor(unit, in: block, target: Self.followTarget, inRange: false))
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.check) {
                    if current() { frames.landed = frames.content }
                }
            }
        }
    }

    #if DEBUG
    /// Test aid: "-SVLandByEstimate YES" makes a marked unit's first scroll go by the estimate by characters, as one
    /// made before the text's layout is in would, so a test can see the check land it again (the device run review,
    /// finding 3).
    private static var landsByEstimate: Bool { UserDefaults.standard.bool(forKey: "SVLandByEstimate") }
    #else
    private static let landsByEstimate = false
    #endif

    /// Where the marked unit's first line is now, in the reading area: measured from its text in a paragraph or a note
    /// (FrameStore.markedY); from its block otherwise, where a heading starts and a summary's line is estimated.
    private func markedTop(_ unit: String, in block: ReaderBlock) -> Double? {
        if block.flows { return frames.markedY }
        guard let f = frames.frames[block.index] else { return nil }
        return f.top + ReaderLogic.position(of: unit, in: block, at: .start) * (f.bottom - f.top)
    }

    /// How long a landing waits for the page to settle before it checks where the marked unit is.
    private static let check: TimeInterval = 0.3

    /// Reading without audio moves this screen's place (spec 3.4): Continue, or a parayan's own place; a random
    /// passage moves none. Not while the player lights something here (Follow on or off: Follow changes only what's
    /// drawn, #717), or while the player has this chapter loaded: the player
    /// owns the place then (reader review finding 6). Not when the page hasn't moved since the chapter opened, or
    /// the reader is left before the opening scroll lands (finding 3).
    private func savePlace(chapter: Chapter, blocks: [ReaderBlock]) {
        guard placeTarget != .nowhere, playerLit == nil, nowReading.loadedChapter != shown, !opening else { return }
        if let openedAt, openedAt == frames.signature() { return }
        guard let unit = ReaderLogic.firstUnit(atOrBelow: 0, bottom: frames.screenHeight, blocks: blocks,
                                               frames: frames.frames) ?? chapter.units.first?.id
        else { return }
        settings.setPlace(ContinuePlace(chapter: shown, unit: unit), for: placeTarget)
    }
}

/// The reader's block frames, kept out of SwiftUI's state so scrolling doesn't redraw the page.
final class FrameStore {
    var frames: [Int: BlockFrame] = [:]
    /// The reading area's height.
    var screenHeight: Double?

    /// The unit opened marked, when it flows in a paragraph or note (FlowingPiece): its piece's top in the reading
    /// area, and its first line's top in that piece, from the text's own layout. A heading's or summary's start is
    /// known from its block.
    var markedPieceTop: Double?
    var markedLineTop: Double?
    /// The page's content (all the blocks), in the reading area: its top moves as the page scrolls, and its width is
    /// the text's.
    var content: CGRect?
    /// The content as the last landing of the marked unit left it. Nil while a landing is under way
    /// (ChapterView.landMarked).
    var landed: CGRect?
    /// The number of the latest landing of the marked unit: a newer one takes over from one under way. 0 before the
    /// first.
    var landing = 0
    /// The reader has scrolled since the marked unit last landed, so the text flowing again leaves the page alone.
    var scrolledSinceLanding = false

    /// The marked unit's first line in a paragraph or note, in the reading area's coordinates, as measured.
    var markedY: Double? {
        guard let piece = markedPieceTop, let line = markedLineTop else { return nil }
        return piece + line
    }

    /// The marked unit's start in its block, from 0 to 1, as measured. Nil until it's measured, or when the
    /// measurement isn't inside the block's frame.
    func markedStart(in block: BlockFrame?) -> Double? {
        guard let block, let y = markedY, block.bottom - block.top > 0, y >= block.top - 1, y <= block.bottom + 1 else { return nil }
        return (y - block.top) / (block.bottom - block.top)
    }

    /// The content moved: the page scrolled, or the text flowed again (a new width or text size), which changes the
    /// content's size. Both come in one frame, so a move with the size unchanged is a scroll
    /// (ReaderLogic.scrolledSinceLanding). Returns whether the text flowed again since the last frame.
    func contentMoved(to frame: CGRect) -> Bool {
        let before = content
        content = frame
        if let landed, ReaderLogic.scrolledSinceLanding(landedY: landed.minY, landedWidth: landed.width, landedHeight: landed.height,
                                                        y: frame.minY, width: frame.width, height: frame.height) {
            scrolledSinceLanding = true
        }
        guard let before else { return false }
        return abs(frame.width - before.width) >= 1 || abs(frame.height - before.height) >= 1
    }

    /// The first visible block and where its top is, to tell whether the page has moved.
    func signature() -> String? {
        guard let first = frames.filter({ $0.value.bottom > 0 }).min(by: { $0.key < $1.key }) else { return nil }
        return "\(first.key)@\(Int(first.value.top.rounded()))"
    }
}

/// One piece of a paragraph: whole sentences joined by spaces (ChapterView.flowing). Its own view so that only the
/// piece holding the lit sentence reads the lit word: Observation tracks what a view's body reads, so a new word
/// redraws this piece alone (#716).
///
/// The sentence being read gets the highlight behind it, the primary text color (it passes contrast on the
/// highlight in every theme where the secondary color does not; AmritBani review finding 5) and an underline in
/// the bar color, so it never relies on the tint alone (finding 2). SwiftUI's Text draws the underline at the
/// font's own weight, which grows with the text; it can't make it thicker. Inside it, the word being read is
/// drawn in the page color on the bar color (AmritBani #673), when the player's count of the sentence's words
/// matches this one's (AmritBani word highlight review, finding 1). With a play hook, each sentence is a link to
/// its own ID.
private struct FlowingPiece: View {
    let units: [TextUnit]
    let color: Color
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    /// The unit drawn as being read (Follow on), or nil.
    let lit: String?
    /// The favorite opened here, or nil.
    let marked: String?
    let theme: AppTheme
    let links: Bool
    /// Settings, Highlight each word.
    let showsWord: Bool
    let nowReading: NowReading
    /// The chapter's frames. The piece holding the marked unit reports where its first line is (FrameStore.markedY).
    let frames: FrameStore

    var body: some View {
        // The lit word is read only in the piece holding the lit sentence, and only with the setting on.
        let holdsLit = lit.map { id in units.contains { $0.id == id } } ?? false
        let word = holdsLit && showsWord ? nowReading.word : nil
        let text = Text(attributed(word: word))
            .font(.system(size: fontSize, design: .serif))
            .lineSpacing(lineSpacing)
            .fixedSize(horizontal: false, vertical: true)
        if let start = marked.flatMap({ ReaderLogic.utf16Start(of: $0, in: units) }) {
            // Where the text itself put the marked unit's first line, so its landing needn't trust the estimate by
            // characters, which is a few lines off deep in a paragraph many screens tall (ChapterView.landMarked).
            text
                .onPreferenceChange(Text.LayoutKey.self) { layouts in
                    frames.markedLineTop = layouts.first.flatMap { Self.lineTop(in: $0.layout, at: start) }
                }
                .onGeometryChange(for: Double.self) { $0.frame(in: .named(ChapterView.viewport)).minY } action: { top in
                    frames.markedPieceTop = top
                }
        } else {
            text
        }
    }

    /// The top of the line holding the character at `start` (UTF-16, from the text's first character), in the text's
    /// own coordinates.
    private static func lineTop(in layout: Text.Layout, at start: Int) -> Double? {
        guard let first = layout.first?.first?.characterIndices.first else { return nil }
        for line in layout {
            for run in line where run.characterIndices.contains(where: { first.distance(to: $0) >= start }) {
                return line.typographicBounds.rect.minY
            }
        }
        return nil
    }

    private func attributed(word: PlaybackLogic.LitWord?) -> AttributedString {
        var text = AttributedString()
        for (i, unit) in units.enumerated() {
            let isLit = unit.id == lit
            // The lit word's place in this sentence, when the counts agree.
            var range: Range<String.Index>?
            if isLit, let word, word.unit == unit.id {
                let ranges = ReaderLogic.wordRanges(in: unit.text)
                if ranges.count == word.count, ranges.indices.contains(word.index) { range = ranges[word.index] }
            }
            let segments: [(Substring, Bool)] = range.map {
                [(unit.text[..<$0.lowerBound], false), (unit.text[$0], true), (unit.text[$0.upperBound...], false)]
            } ?? [(unit.text[...], false)]
            var piece = AttributedString()
            for (part, isWord) in segments where !part.isEmpty {
                var seg = AttributedString(String(part))
                seg.foregroundColor = color
                if isLit {
                    seg.backgroundColor = isWord ? theme.highlightBarColor : theme.highlightColor
                    seg.foregroundColor = isWord ? theme.backgroundColor : theme.primaryTextColor
                    seg.underlineStyle = Text.LineStyle(pattern: .solid, color: theme.highlightBarColor)
                } else if unit.id == marked {
                    // The favorite or search result opened here: the softer marked tint behind it (phone test T20).
                    // The highlight means "being read". The text takes the primary color: a note's secondary color
                    // is too faint on the tint. The underline is the accent.
                    seg.backgroundColor = theme.markedColor
                    seg.foregroundColor = theme.primaryTextColor
                    seg.underlineStyle = Text.LineStyle(pattern: .solid, color: theme.accentColor)
                }
                if links { seg.link = ReaderLogic.unitURL(unit.id) }
                piece += seg
            }
            text += piece
            if i < units.count - 1 { text += AttributedString(" ") }
        }
        return text
    }
}
