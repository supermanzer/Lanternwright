# F11: the ninth playtest (notes #120-#141, 2026-12-12)

Read them with `.build/release/Lanternwright --feedback` (open the PNGs). Design rules: `P03-one-law-per-world.md`. Work top to bottom within your queue; one commit per task; the CLAUDE.md review step applies to each task. Log defaults in `docs/OPEN-QUESTIONS.md`, do not block on the user. Tick the box here and add `> done:` with `review: pass`.

## Builder A (Render, Audio, World)
- [x] **A1 (P03) Water columns.** `World/WaterColumns.swift` to the interface in P03 3.1: four columns, valves, brass pipe runs from column 3 to 1 and 2, the carved water line on each gate lintel, float-and-light readout; all on dry ground on the route, each gate visible from its column. FIRST commit is the API with placeholder geometry, merged at once so B can start. Retired props (P03 3) hidden. Accept: frames of each column at low, target and high level; no required spot floodable (selftest); PROPS audit clean.
  > done: 2026-12-12 (a/f11: 2fe11f7 API, b3d2401, 9b9edf2). World/WaterColumns.swift; columns at ArchiveLayout.column; the old devices and their colliders are recorded as retired and switched off by `ArchiveRetired.live`, **which B6 must set true** (and stop `IlseRoute.syncRod` un-hiding the rod). Frames `--state colNN`, views ta-col0..3, ta-col1-gate..3, ta-columns. Q160. Optional, not done: the pipe gutter stands only ~1 cm proud; the hum and reed have no mix selftest and nobody has heard them.
  > review: pass (second round; round one: bay signboards, knee-high pipes across paths, column positions outside Layout.swift).
- [x] **A2 (#122) Stones off the path.** Each resonance stone moves 4-7 m to one side of the path; a worn dirt spur (trodden earth, not the lantern path's paving) leads from the path to each, as if keepers walk to them and the path to the lighthouse came later. Positions only in `World/Layout.swift`; you may edit the Navigation section for the spurs. Accept: frames from the path at each stone; nav-audit and bots pass; stone glyph still readable.
  > done: 2026-12-12 (a/f11: 052d65f, 321bd20). Stones 6.5 m off the path at the end of trodden-earth spurs (`Layout.stoneSpurs`); the path, pads and navigation use `tideWaypoint`/`windWaypoint`/`summitWaypoint`. Views stone-tide/wind/summit. **Held off main until B6:** two nokbot pins for Oren's old Archive puzzles flip with the tide phase the bot arrives at (the reviewer reproduced it by adding a wait on the parent commit). Run alone, `--selftest nokbot` can also fail for Ilse (archive-pipes) at some arrival delays; B6 deletes that device. Optional, not done: the wind stone's spur barely reads in shade.
  > review: pass (second round; round one: no selftest for the spurs, a shimmer target still aimed at the stone).
- [x] **A3 (#133, #135) Floating stands.** The upper-terrace stand floats (placed from base noise, not the built terrain). Fix the cause and add a selftest that every placed prop in all three worlds meets the ground. Accept: frames of #133 and #135 camera positions.
  > done: 2026-12-12 (a/f11: ddd6545). The far-glass posts took their height from base noise; they stand on the built ground now. Also seated: the ledger-stack shelving, the lost fork, the mast lantern, the weathervane tail. `--selftest grounded` (all three worlds). **The check is lenient** (overlapping bounding boxes count as support, hidden items are skipped), so a pass does not prove nothing hangs. After B6, re-check the retired items (the ledger key and the prism ring pass only through that leniency). Optional, not done: a 13 cm gap under the lantern room's glazing bars (likely hidden by the gallery deck); `Vantage.eye` still uses the base height (view framing only).
  > review: pass.
- [x] **A4 (#128, also #118; #137) Flicker.** Door-frame wall flickering grey/brick at about (-62.9, 6.5, 16.1) Archive; the crosses in the dome's round windows. Fix the z-fighting or aliasing at its cause. Reported twice: verify with a moving camera (several sub-pixel offsets), not one frame.
  > done: 2026-12-12 (a/f11: f7087f5, 3e69964 and the corner fix). The ledger room's pieces butt, its wall tops end inside the cap band; selftest 'coplanar' (no shared planes; no line of sight through the doorway wall or top corners). Not covered: 32 other coplanar pairs in `ta_dome`, and `ta_stacks`.
  > review: two rounds of required changes (slit over the lintel, then corner tunnels), both fixed; the second fix is covered by the selftest rays, not re-reviewed.
- [x] **A5 (#125) Door leaf.** The lighthouse door reads as a rectangle plus a disc. One arched leaf, planks continuous into the arch, iron bands. Accept: frame at the #125 camera, open and shut.
  > done: 2026-12-12 (a/f11: 3cc875c and the `dooropen` fix after it). The leaf is one arched prism with its three studded straps; `--state dooropen` shows it open as the game does. The swung leaf's crown passes into the voussoirs by about 20 cm (the reviewer's estimate; the old disc did the same).
  > review: pass.
- [x] **A6 (#139) No light through stone.** Beams end where they meet a wall. Accept: frame at #139; selftest of beam length against wall geometry.
  > done: 2026-12-12 (a/f11: 059e497, 80e9b02 and the follow-up). No beam runs into or out of stone: a slit for the chamber's white beam, column shafts under raised caps, Varrow's stone beams aimed at the top of the lens. Selftest 'beams' casts every beam as posed. The wind beam still passes a pine crown (foliage), and its outer edge grazes the tower 4 m short of its end.
  > review: two rounds of required changes, all made; the last two small ones are covered by the selftest, not re-reviewed.
- [x] **A7 (#124) Glass Wood tones.** The altar lenses' and that island's tones are harsh: lower in frequency, softer attack and partials, consonant with each other (the three must stay tellable apart and matching the glyph ranks). Accept: level/spectrum selftest; list old and new Hz.
  > done: 2026-12-12. Glass Wood sounds are low, harmonic and swell in. Old -> new Hz: pillars 293.66/369.99/440/523.25/587.33 -> 146.83/185/220/261.63/293.66; lens (all worlds) 880/1318.5/1760/2217.5 -> 220/293.66/369.99/440; ambient crystals 587.33/739.99/880/1174.66 -> 293.66/369.99/440/587.33; mirror tick 1174.66 -> 587.33; island receivers 293.66/440/587.33 -> 146.83/220/293.66; wrong note 311.13+261.63 -> 220+185; lamp catching 293.66-880 -> 146.83-440. Varrow's stones unchanged. Q162 (pillar 4 = the tide stone's pitch) is for the user. Nothing has been listened to.
  > review: pass.
- [x] **A8 (#134, #109) The lens in hand.** Any remaining "Take the lens" or "Return through the lens" spot (Varrow, Glass Wood, Archive) has a clearly visible lens that disappears when taken. Accept: frame per spot.
  > done: 2026-12-12 (a/f11: af3f5f1, 4fb236c). The glass stands in a brass rim on its own stand; taking it (or the fork) removes it, and a new game shows it again. "Return through the lens" spots are doorways and stay. B6: once `ArchiveRetired.live`, disable the two "Take" prompts too. Optional, not done: the disc reads more like a mirror than glass.
  > review: pass.
- [x] **A9 (#140) Tableau.** After A1: the shadow figures show the law (one figure shutting a valve beside a column with water at a line; the other joining two columns) rather than two posed figures. Accept: frames of both sides.
  > done: 2026-12-12. Ilse shuts a lever valve beside a column at its line, Oren opens the link valve between a full and a low column; the near figure stands, the far one kneels (Q161).
  > review: two rounds of required changes, all made; the last (Ilse's kneel) is checked in a frame, not re-reviewed.
- [x] **A10 (found in the A9 review).** Oren's tableau lantern (about 49.6, -42) appears to stand under water in the gallery court, so an Oren player may not be able to light it before solving. Accept: check reach at every water state; move it to dry ground if needed.
  > done: 2026-12-12 (a/f11). Done as round-2 C6: the tableau moved 4 m west, outside the gallery court; both lanterns dry and in reach at every water state.
  > review: pass.

## Builder B (Game, story, movement, navigation, pages)
- [x] **B1 (#120) Wording.** Page 2: "The old standing things on this island" becomes "The stones on this island" (user's request); check every other text for the phrase. Update the pin.
  > done: page 2 reworded, pin updated, Q143. No other player-facing text used the phrase. review: pass
- [x] **B2 (#121) Guide light restraint.** Varrow's quay light appears only after all three stones have been struck before the quay was seen (not on the first or second). Its 60 s timer, and every puzzle timer, does not run while the feedback box, journal or menu is open. Accept: selftests for both.
  > done: light only after all three stones are struck early; clocks stop under the journal, feedback box and menu (not mid-crossing). Selftests in varrow-opening. Blind-bot Oren pins moved (tide phase, Q144). review: pass
- [x] **B3 (#123) Rubbings.** Striking a stone records its rubbing (no zoom needed). An empty slot says how to fill it. Saves with `struck_*` and no `seen_*` are healed on load.
  > done: a strike records tone and rubbing; empty slot reads "touch the stone to take it"; old saves healed on load (Q145). review: pass
- [x] **B4 (#126) The door's answer is the lamp's ringing.** The plates take the phrase the lamp rings on the return from the Glass Wood (`answerPhrase` / `ToneTable.answerHz`), which the player has heard. It must ring again whenever the player comes back to the door, and the lighthouse beam must flash in step with it or not contradict it. The page or notebook line that described the old flash-length rule is updated. Accept: bot solves the door from the phrase; selftest that phrase and plate order are one datum.
  > done: (b/f11, 2026-12-12) The door takes the lamp's four-note phrase (wind, stone, wind, tide; ToneTable.answerPlates is the one datum). The beam flashes once per note; the plates' length bars are gone; the lamp rings on the return, on coming within 40 m, and once a beam cycle while you stay. 2235 PASS, 0 FAIL; frame at lh-plates8 shows the bars gone. Q146 (the orrery has no clue until B6). review: pass
- [x] **B5 (P03 rule 2; #127, #136, #138, #134) Honest prompts.** No prompt unless the action does something now; no noun for an unheld or unseen object; other sibling's machines silent and unprompted; taken items lose their prompt. A selftest walks every interactable in every state the bots visit.
  > done: (b/f11, 2026-12-12, built after B6) Game/Offers.swift is the one rule read by crosshair, prompt, click and the sight-only bot; the empty-ring words are gone; a taken fork or lens is hidden. Selftest 'honest' walks 16 states a frame each (189 prompts offered, 21 silent). 2267 PASS, 0 FAIL. Left: the noun check covers a fixed word list; 'Step into the light' is a prompt for walking, not clicking. review: pass
- [x] **B6 (P03 section 3; #129, #130, #131, #132, #141) The column puzzle.** `Game/ColumnPuzzle.swift` against A1's interface: rules, prompts ("Turn the valve"), saves, gate latch and lift, drain, both routes, Archive guide light removed, pages 11/13 sentences, `PuzzleGraph` and bots. Accept: bots solve both routes from a fresh game; selftests for wrong level, both link choices, save/load mid-solve, old solved saves.
  > done: (b/f11, 2026-12-12) Game/ColumnPuzzle.swift: five valves ("Turn the valve"), shut holds the water where seen, links share it, a gate latches after 1.5 s of still water within 0.06, any order; drain; saves (SaveData.columns); old devices retired (ColumnPuzzle.enabled), Archive guide light only to the gallery after the drain; pages 11/13 (Q147); a dry trail 'column rim' to the columns. Both routes solved by bot; 2258 PASS, 0 FAIL. Frames ta-col1/3/1-gate. Stranger test (batch acceptance) not run. B5 was moved after this. review: pass

## Acceptance for the batch (reviewer)
Selftest 0 FAIL on main; frames at every note's camera; the **stranger test** (P03 rule 7) on the Archive from arrival to drain; app rebundled; then the user plays.

## Not in this batch
#117 (Glass Wood folded note unreadable before its puzzle): intended since F07, unchanged, user to confirm.

## Round 2: readability (stranger test 1, 2026-12-12: FAIL)

A reviewer with only frames, prompts and pages 11/13 knew to turn a valve but could not tell what a gate wants or whether a valve is open. The design holds (target beside a live readout); the player cannot tell the two apart. (Its "gates stay shut at the right level" was an artifact of forced frames: a gate needs 1.5 s of still water plus the lift. Make accept frames with the game simulated at least 6 s.)

### Builder A (World)
- [x] **C1 One scale.** Gate carving and column scale show the same ten ticks. The target is a brass notch/bracket at the exact height, not a fill that reads as water; the low (0.20) target is as legible as the others. The float's light lands on the same scale.
  > done: 2026-12-12 (a/f11). One `addScale` draws the ten ticks on the columns and on both faces of each gate's board; the target is a brass notch as tall as the tolerance.
  > review: pass.
- [x] **C2 A match shows.** While the light is in the notch the notch changes colour distinctly; the gate then visibly latches and lifts. Frames: off, matched, open.
  > done: 2026-12-12 (a/f11). The notch turns green only when its gate can open (held, still, on the line; one rule, `ColumnPuzzle.holdsLine`), and stays so once the gate is open. States `gatematch`, `gateopen`.
  > review: pass.
- [x] **C3 Valve state.** A clear quarter turn: handle along the pipe = open, across = shut, legible from where the valve is turned. Water seen moving when it moves.
  > done: 2026-12-12 (a/f11). Handle along the pipe = open, across = shut; the sea pipe is one run into a small well; bright rings travel with moving water, the slow tide included. State `flowing` for a mid-flow frame (a still frame cannot show movement: give a reviewer two).
  > review: pass.
- [x] **C4 Clutter.** The float's sky beam is dimmer than the gate beam or gone; the teaching column's pipe end (white ring on the ground) reads as what it is; no lantern hides column 3's pipework; identify the distant orbs seen behind columns 1 and 2 and remove them if they are leftovers.
  > done: 2026-12-12 (a/f11). Sky beam removed; pipe end is a stone well with water; no route lantern within 5.5 m of a column. The distant orbs are the quay return lenses (the way back), kept.
  > review: pass.
- [x] **C5 (#129, #130) Seen from the gate.** From the cameras of #129 and #130 at eye height (y + 1.7) today only door and wall are in frame. Standing at each gate, the target and the current level must be in view or one obvious look away.
  > done: 2026-12-13 (a/f11). The readout is on each gate's door at eye height, both faces, and lifts with it (lift now 3.2 m); each target is also carved on its column's scale, dry at every tide. The copy on the door floods at high tide by design (Q166). From the usual working spot column 1's notch sits at the top edge of a level view.
  > review: pass (third pass).
- [x] **C6** = A10 above.
  > done: 2026-12-12 (a/f11). Same as A10 (above).
  > review: pass.

### Builder B (Game)
- [x] **C7 Prompts say which way.** "Open the valve" / "Shut the valve" from the valve's state.
  > done: (b/f11, 2026-12-12) ColumnPuzzle.prompt(_:) read by Game.displayPrompt: "Open the valve" / "Shut the valve" from the valve's flag. 2317 PASS, 0 FAIL. review: pass
- [x] **C8 Arrival.** `ArchiveLayout.arrivalYaw` still faces the retired tide gauge, so the player arrives looking at empty sea. Face inland so the first thing seen leads to column 0; update the Q120 pin.
  > done: (b/f11, 2026-12-12) ArchiveLayout.arrivalYaw(at:) faces column 0 from either quay (Q148); walking straight on reaches it (bot, 0.95 m). 2318 PASS, 0 FAIL. For A / the stranger test: column 3 stands nearer and larger than column 0, a few degrees off centre; Oren's quay has no cobbles underfoot. review: pass

Then: stranger test again (reviewer), rebundle, user plays.
