import Foundation

/// What is being read aloud right now: the chapter and the unit to highlight (spec 3.2, 3.3). The reader draws
/// the highlight from here and keeps it in view. The player sets it from its timings (step 5, #681). The debug
/// launch argument "-SVLight <unit>" also sets it, for screenshots.
@Observable
final class NowReading {
    var chapter: String?
    /// The unit lit now, or nil (before the first unit, or on a unit whose timing failed its check).
    var unit: String?
    /// The unit playing now, lit or not. Follow keeps it in view even when its timing failed and nothing is
    /// lit, as AmritBani follows the line playing (player review finding 7).
    var playing: String?
    /// The word being read inside the lit unit, when it has word times (#716). Only the paragraph holding the lit
    /// unit reads it, so a new word redraws that paragraph alone.
    var word: PlaybackLogic.LitWord?
    /// The chapter loaded in the player, playing or paused. The player owns the Continue place for it, so the
    /// reader doesn't save one there, even while a dark unit plays and nothing is lit (spec 3.4).
    var loadedChapter: String?

    /// "Play from here": called with a chapter key, a unit ID and the screen's place target when a sentence is
    /// tapped, so a tap in a parayan's chapter or a random passage writes where that screen's play writes (step 8).
    /// Nil until the player exists; while it is nil the sentences aren't links. Observed, so a chapter already on
    /// screen turns its sentences into links when the player sets it (reader review finding 9).
    var playFrom: ((_ chapter: String, _ unit: String, _ target: PlaybackLogic.PlaceTarget) -> Void)?

    var canPlayFrom: Bool { playFrom != nil }

    func light(_ unit: String) {
        chapter = ReaderLogic.chapterKey(ofUnit: unit)
        self.unit = unit
        playing = unit
        word = nil
    }
}
