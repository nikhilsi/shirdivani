import UIKit

/// Keeps the screen awake while a chapter's own recording plays, so reading along isn't cut off by auto-lock
/// (spec 3.3; player review finding 3). Copied from AmritBani: each reader holds and releases by its own token,
/// so the order screens appear and disappear in can't undo it. When the player moves to the next chapter and the
/// screen follows, the new reader appears before the old one disappears (AmritBani step 6 review, finding 3).
enum ScreenAwake {
    private static var holders: Set<UUID> = []

    static func set(_ awake: Bool, for holder: UUID) {
        if awake { holders.insert(holder) } else { holders.remove(holder) }
        UIApplication.shared.isIdleTimerDisabled = !holders.isEmpty
    }
}
