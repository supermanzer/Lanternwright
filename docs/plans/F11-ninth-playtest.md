# F11: the ninth playtest (notes #120-#141, 2026-12-12)

Read them with `.build/release/Lanternwright --feedback` (open the PNGs). Design rules: `P03-one-law-per-world.md`. Work top to bottom within your queue; one commit per task; the CLAUDE.md review step applies to each task. Log defaults in `docs/OPEN-QUESTIONS.md`, do not block on the user. Tick the box here and add `> done:` with `review: pass`.

## Builder A (Render, Audio, World)
- [x] **A1 (P03) Water columns.** `World/WaterColumns.swift` to the interface in P03 3.1: four columns, valves, brass pipe runs from column 3 to 1 and 2, the carved water line on each gate lintel, float-and-light readout; all on dry ground on the route, each gate visible from its column. FIRST commit is the API with placeholder geometry, merged at once so B can start. Retired props (P03 3) hidden. Accept: frames of each column at low, target and high level; no required spot floodable (selftest); PROPS audit clean.
  > done: 2026-12-12 (a/f11: 2fe11f7 API, b3d2401, 9b9edf2). World/WaterColumns.swift; columns at ArchiveLayout.column; the old devices and their colliders are recorded as retired and switched off by `ArchiveRetired.live`, **which B6 must set true** (and stop `IlseRoute.syncRod` un-hiding the rod). Frames `--state colNN`, views ta-col0..3, ta-col1-gate..3, ta-columns. Q160. Optional, not done: the pipe gutter stands only ~1 cm proud; the hum and reed have no mix selftest and nobody has heard them.
  > review: pass (second round; round one: bay signboards, knee-high pipes across paths, column positions outside Layout.swift).
- [ ] **A2 (#122) Stones off the path.** Each resonance stone moves 4-7 m to one side of the path; a worn dirt spur (trodden earth, not the lantern path's paving) leads from the path to each, as if keepers walk to them and the path to the lighthouse came later. Positions only in `World/Layout.swift`; you may edit the Navigation section for the spurs. Accept: frames from the path at each stone; nav-audit and bots pass; stone glyph still readable.
- [ ] **A3 (#133, #135) Floating stands.** The upper-terrace stand floats (placed from base noise, not the built terrain). Fix the cause and add a selftest that every placed prop in all three worlds meets the ground. Accept: frames of #133 and #135 camera positions.
- [ ] **A4 (#128, also #118; #137) Flicker.** Door-frame wall flickering grey/brick at about (-62.9, 6.5, 16.1) Archive; the crosses in the dome's round windows. Fix the z-fighting or aliasing at its cause. Reported twice: verify with a moving camera (several sub-pixel offsets), not one frame.
- [ ] **A5 (#125) Door leaf.** The lighthouse door reads as a rectangle plus a disc. One arched leaf, planks continuous into the arch, iron bands. Accept: frame at the #125 camera, open and shut.
- [ ] **A6 (#139) No light through stone.** Beams end where they meet a wall. Accept: frame at #139; selftest of beam length against wall geometry.
- [ ] **A7 (#124) Glass Wood tones.** The altar lenses' and that island's tones are harsh: lower in frequency, softer attack and partials, consonant with each other (the three must stay tellable apart and matching the glyph ranks). Accept: level/spectrum selftest; list old and new Hz.
- [ ] **A8 (#134, #109) The lens in hand.** Any remaining "Take the lens" or "Return through the lens" spot (Varrow, Glass Wood, Archive) has a clearly visible lens that disappears when taken. Accept: frame per spot.
- [ ] **A9 (#140) Tableau.** After A1: the shadow figures show the law (one figure shutting a valve beside a column with water at a line; the other joining two columns) rather than two posed figures. Accept: frames of both sides.

## Builder B (Game, story, movement, navigation, pages)
- [x] **B1 (#120) Wording.** Page 2: "The old standing things on this island" becomes "The stones on this island" (user's request); check every other text for the phrase. Update the pin.
  > done: page 2 reworded, pin updated, Q143. No other player-facing text used the phrase. review: pass
- [x] **B2 (#121) Guide light restraint.** Varrow's quay light appears only after all three stones have been struck before the quay was seen (not on the first or second). Its 60 s timer, and every puzzle timer, does not run while the feedback box, journal or menu is open. Accept: selftests for both.
  > done: light only after all three stones are struck early; clocks stop under the journal, feedback box and menu (not mid-crossing). Selftests in varrow-opening. Blind-bot Oren pins moved (tide phase, Q144). review: pass
- [x] **B3 (#123) Rubbings.** Striking a stone records its rubbing (no zoom needed). An empty slot says how to fill it. Saves with `struck_*` and no `seen_*` are healed on load.
  > done: a strike records tone and rubbing; empty slot reads "touch the stone to take it"; old saves healed on load (Q145). review: pass
- [ ] **B4 (#126) The door's answer is the lamp's ringing.** The plates take the phrase the lamp rings on the return from the Glass Wood (`answerPhrase` / `ToneTable.answerHz`), which the player has heard. It must ring again whenever the player comes back to the door, and the lighthouse beam must flash in step with it or not contradict it. The page or notebook line that described the old flash-length rule is updated. Accept: bot solves the door from the phrase; selftest that phrase and plate order are one datum.
- [ ] **B5 (P03 rule 2; #127, #136, #138, #134) Honest prompts.** No prompt unless the action does something now; no noun for an unheld or unseen object; other sibling's machines silent and unprompted; taken items lose their prompt. A selftest walks every interactable in every state the bots visit.
- [ ] **B6 (P03 section 3; #129, #130, #131, #132, #141) The column puzzle.** `Game/ColumnPuzzle.swift` against A1's interface: rules, prompts ("Turn the valve"), saves, gate latch and lift, drain, both routes, Archive guide light removed, pages 11/13 sentences, `PuzzleGraph` and bots. Accept: bots solve both routes from a fresh game; selftests for wrong level, both link choices, save/load mid-solve, old solved saves.

## Acceptance for the batch (reviewer)
Selftest 0 FAIL on main; frames at every note's camera; the **stranger test** (P03 rule 7) on the Archive from arrival to drain; app rebundled; then the user plays.

## Not in this batch
#117 (Glass Wood folded note unreadable before its puzzle): intended since F07, unchanged, user to confirm.
