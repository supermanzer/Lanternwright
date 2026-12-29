import Foundation

/// S03: the story's own words that are not journal pages. Each is a single constant, so the user can edit it later (they have changed their mind about wording before, #56).
enum Story {
    /// The note nailed to the lighthouse door after the Glass Wood (user decision 2, 2026-10-28). Draft wording; read at the door, logged in the Notebook, not a page.
    /// F05 S3 (#65): the quiet line at the moment the Glass Wood's altar is solved, so the player knows to go back (no prompt, no marker); the return ring also glows brighter from then on.
    static let lampWaitingLine = "The lamp is waiting."
    /// F06 B2b: the locked door's line once the player is back with the altar solved: one short line pointing at the plates without naming them.
    static let doorLockedReturned = "Locked. The stones beside it are listening."
    /// B8 (Q132): said when a stone is struck before it can answer (the first time and after a long gap). It is TRUE of the game: the strike was heard, it did not take, the order is not the
    /// problem and something else comes first. It names neither the quay nor a stone. Wording for the user to edit.
    static let earlyStrikeLine = "The stone rings, and the ring goes nowhere. It is not ready to be answered, whatever the order. Something comes first."
    /// F11 B2 (#121): the same once all three stones have been struck early, when the guide light appears (with guidance on). F14.1 (#160): it names what the player then sees from the hill whatever the guidance: the mooring lamp, which blazes until it is touched.
    static let earlyStrikeLightLine = "The stone rings, and the ring goes nowhere. It is not ready to be answered, whatever the order. Something comes first. Over the hill, down by the water, a light is burning."
    /// F12.7 (#142): said once when the player walks up to the unfinished quay. It wakes nothing: it points at the lamp, which is the thing to touch. Wording for the user to edit.
    static let quayShoreLine = "The water is too deep to cross here. On the mooring post a lamp still burns."
    /// F12.7: the lamp's answer. Touching it is what wakes the stones. It names neither the stones nor the order.
    static let quayLampLine = "Nothing answers. Whatever raises the quay is somewhere else on the island."
    /// The same, the first time, for a player who has already struck a stone and been told it was not ready (`earlyStrikeLine`: "something comes first"). This is the answer to that line.
    static let quayLampAfterStrikeLine = quayLampLine + " The stones are listening now."
    /// The line after the second account at the altar (the "(end of the second world)" suffix is gone from the player's text).
    static let endOfWorldLine = "Two accounts, one light. You will have to choose whose you carry."
    static let ilseAccount = "Ilse: \"He took the lens and went through before the lamp was lit. I have kept it burning for him since.\""
    static let orenAccount = "Oren: \"She would not follow, so I went ahead, and I have waited here since.\""
    static let doorNote = "Whoever reads this: the lamp is waiting at the top. Bring what you have heard."
    /// F09.8 (#114): the FIRST note on the door, before anyone has been through the lens: Ilse, two lines. It says the door will not open yet and where to go, and names no stone. (Wording for the user to edit: docs/plans/F09-seventh-playtest.md, F09.8 done note.)
    static let doorNoteFirst = "The door will not open for me alone.\nOren's lens is down the hill, where the quay meets the water. That is where I left him."

    /// P02.3 (Q78), F11 B4: the Notebook's fallback hint for a player who keeps missing the plates. It keeps the order the stones were met in and says where the answer is heard, without
    /// stating it. Draft wording for the user to edit.
    static let platesHint = "I learned the stones as water, wind, stone. The lamp does not keep that order. It rings its own each time it calls: listen at the door, and give it back."

    /// F12.11: the lower half of Maren's last entry, found in the ledger the lift brings home (page 15 breaks off at "to the"). It must not say what became of her, nor whose fault anything was (S02 decision 3; F13).
    /// Its last sentence is the Chain Lamp's height. Draft wording for the user to edit (docs/OPEN-QUESTIONS.md, Q170); the drawing under it is `OverlayView.drawDomeSketch`.
    static let ledgerHalfID = "ledger_half"
    static let ledgerHalf = "\u{2026}two lights. One is where it has always been. The other I had never seen from here, and tonight I mean to make for them both.\nThe empty ring on the chain has no name yet and no lamp. If the chain is dark, float a light up to it. It hangs one mark above the half, and a little more."
    /// F12.2: the one line after the Chain Lamp's light has left the dome. Draft wording (Q171).
    static let archiveEndLine = "The light has gone into the chamber behind the dome."
    /// F14.4: the Archive's shut doors (the dome's two and the chamber's), tried.
    static let archiveDoorShut = "Shut, and no keyhole. It does not open by hand."
    /// F13.3 (plan section 7): the one quiet line after the closing page. Draft wording for the user to edit (Q185).
    static let closingLine = "The other sibling\u{2019}s way is still there. A new game begins at the dock."

    /// Notebook lines by id (what `StoryState.notes` holds), in the order they would be shown.
    static let notes: [(id: String, text: String)] = [("door_note_first", doorNoteFirst), ("door_note", doorNote), ("plates_hint", platesHint), (ledgerHalfID, ledgerHalf)]
    static func noteText(_ id: String) -> String? { notes.first { $0.id == id }?.text }
}
