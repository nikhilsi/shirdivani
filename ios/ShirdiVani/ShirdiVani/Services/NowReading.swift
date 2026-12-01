import Foundation

/// What is being read aloud right now: the chapter and the unit to highlight (spec 3.2, 3.3). The reader draws
/// the highlight from here and keeps it in view. The player sets it from its timings (step 5, #681); until
/// then only the debug launch argument "-SVLight <unit>" sets it, for screenshots.
@Observable
final class NowReading {
    var chapter: String?
    var unit: String?

    /// "Play from here": called with a chapter key and a unit ID when a sentence is tapped. Nil until the
    /// player exists; while it is nil the sentences aren't links. Observed, so a chapter already on screen
    /// turns its sentences into links when the player sets it (reader review finding 9).
    var playFrom: ((_ chapter: String, _ unit: String) -> Void)?

    var canPlayFrom: Bool { playFrom != nil }

    func light(_ unit: String) {
        chapter = ReaderLogic.chapterKey(ofUnit: unit)
        self.unit = unit
    }
}
