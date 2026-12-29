# F14: eleventh playtest (notes #160-#175)

Written 2026-12-28. The user, 2026-12-28: "start the dissonance fix from the saved patch. Then move on to the new feedback I provided in my most recent play-through that occurred today."
Read each note whole, with its screenshot: `.build/release/Lanternwright --feedback`.

## 1. What the playtest showed
The user played Oren's route from a new game, solved the Ledger Lift and the Chain Lamp, found the way to the Two Lamps by guessing, and **stopped in the first pan with the gate open** (#173-#175). They have not seen the fog pan or an ending.

| Notes | What it says | Task |
|---|---|---|
| #144-#146 | Dissonance | F12.3 (existing, from the saved patch) |
| #160, #162 | The stone's line points at a light that does not stand out; the odd-shaped quay lamp is the one that draws the eye | F14.1 |
| #161 | "Too deep" is said far from the water | F14.2 |
| #163, #164 | The Glass Wood opens on wind, stone, water, while its page and wall say water, wind, stone | F14.3 |
| #165 | Archive pages are now Oren's | None: by design. The user took Oren's route; the Archive's pages speak in the chosen sibling's voice (`StoryPages.archive`) |
| #166 | The dome's shut door cannot be touched | F14.4 |
| #167 | The dome's light has no source | F14.5 |
| #168, #170 | The chamber behind the dome is empty; the light does not say how to go on | F14.6 |
| #169 | The scratched fork of page 13 should be somewhere prominent, seen before it is understood | F14.7 |
| #171 | The basin float moves jerkily | F14.8 |
| #172 | What the lamps do to the water cannot be read | F14.9 |
| #173, #175 | Gate open, no idea what is still in the way or what to do | F14.10 |
| #174 | Invisible blocking on the stairs | F14.11 |

## 2. Decisions
- **The way on is in the dome's chamber** (F14.6). The user suggested it: "Maybe this would be a good place for a new lens and a door that opens once the dome puzzle is solved?" The Chain Lamp's light goes into the chamber and wakes a lens there, and the chamber's door opens. That lens leads to the Two Lamps. It replaces the lens in the lighthouse as the way to go on, and the Archive's return lens goes back to what it did before F13.3. A player who already reached the Two Lamps, or is saved anywhere on the old way, must still be able to go both ways.
- **The Glass Wood changes, not its page** (F14.3): the order is the rule the whole game teaches.
- **The first pan keeps its puzzle and its law.** What changes is how plainly each action shows its effect and what is still missing. No text states the solution.

## 3. Tasks: stream "path" (branch a/f14-path)
Owns everything outside `Audio/` and the Two Lamps files.

- **F14.1** The mooring-post/quay lamp of #162 (find which one from the screenshot and position) is the lamp that wakes the stones, and is plainly the brightest lamp in view from the hill above the quay. **Accept:** a frame from the crest of the path in which a reviewer who is not told the answer names that lamp as the brightest; the stone's early line still matches what the player then sees; touching it wakes the stones; saves already woken stay woken.
  *Amended 2026-12-28 (coordinator's decision, not the user's):* the line also asked for a frame from #160's own position. That is geometrically impossible: the summit stone stands 2 m ahead there and the hilltop hides the whole shore, so no lamp at the quay can be in it. Note #160 asks for the lamp to stand out "when I look over the hill", which the crest frame shows.
- **F14.2** The "too deep" line waits for the water. **Accept:** selftest: walking the path to the quay, the line is not shown at #161's position (-33.7, -201.4) and is shown only within 6 m of water the player cannot wade.
- **F14.3** Glass Wood: colours, shapes and order agree. **Accept:** following the path of the light and reading the crystals in the order a player meets them (state in the notes what order that is), the solved court gives tide, wind, stone in the colours of the wall's shapes; a selftest solves it so and fails on the old arrangement; a save that already solved it stays solved; frames from #163's and #164's positions, solved and unsolved.
- **F14.4** The dome's shut door can be touched and answers as the lighthouse's locked door does, without giving the solution. **Accept:** a prompt within reach while it is shut, one line of response, no prompt that does nothing once it is open; the interactable audit covers it.
- **F14.5** The light out of the dome has a visible source: a lamp, lens or opening it plainly leaves from. **Accept:** frames from #167's position and from inside the dome in which the beam starts at an object.
- **F14.6** The chamber behind the dome holds the lens to the Two Lamps (section 2). **Accept:** before the Chain Lamp is lit the chamber is shut and does not look like an empty room; after, its door is open and the lens is lit and in view from beside the Chain Lamp; a bot goes from the Chain Lamp to the Two Lamps on foot without leaving the dome area, on both routes; old saves from every step of the old way still get there and back; frames of both states. Remove hints that now point to the lighthouse.
- **F14.7** The scratched tuning fork stands on a column the player passes early in the Archive, large and clear enough to notice. **Accept:** a frame from the path at eye height before the first gate in which a reviewer who is not told of it reports the mark; page 13's words still fit the place, or the old and new words are listed in OPEN-QUESTIONS.
- **F14.12** (story; added 2026-12-28, approved by the user: "Yes, add those lines and leave the makers a mystery." and "Yes, include the page 7 line as written") Lines appended word for word to pages 7, 12 and 14 (listed in OPEN-QUESTIONS Q196). **Accept:** (1) each line is there word for word and nothing else on those pages changed; (2) the SHA-256 pins in SelfTestStory are renewed for exactly pages 7, 12 and 14; (3) every changed page fits its journal and reading card without being cut, shown by frames you open; (4) no other text explains or names who made the Glass Wood; (5) OPEN-QUESTIONS records that the Glass Wood is missing from the chain map on purpose, being Oren's discovery, unknown to the keepers, and that its makers stay an unanswered mystery (Q169); (6) the full selftest shows 0 FAIL.

## 4. Tasks: stream "lamps" (branch b/f14-lamps)
Owns `World/TwoLamps.swift`, `Game/{TwoLampsPuzzle,RippleLaw}.swift`, `Render/Shaders/Pan.swift`, the `LampsLayout` part of `World/Layout.swift`, and the Two Lamps selftests. SPOILERS: keep solutions out of anything the user reads.

- **F14.8** Floats and lamps move smoothly. **Accept:** the cause named; a selftest samples the drawn height at 60 Hz through a whole dip, a lowering and a lifting: no step in speed between two frames larger than 10 % of the peak speed; no jump when an action starts mid-dip.
- **F14.9** Each action in the first pan shows its effect. **Accept:** frames of the pan from the player's stand for every notch, one lamp and two: a stranger who has not read the code sorts them into "water leaps" and "water lies still" at the gate and at the stair, with no wrong answers; the change after an action is in view from where the action is done (state where the eye is and what it sees).
- **F14.10** With the gate open, what is still missing is visible, and trying to go forward says why not. **Accept:** at #173's position the player gets a cause they can see or read (deep water, not an invisible wall) without the solution; from #175's position the unfinished way and the control that changes it are both in one view; three strangers given only frames and prompts in play order from the landing say what to try next at every step up to the far stair, and at least two of the three reach it. If they do not after two rounds, stop and report with options.
- **F14.11** No invisible blocking on the stairs. **Accept:** the cause named; a bot walks up and down every stair of this world in three lanes (left, middle, right) at both speeds, starting and stopping at every step, and is never stopped where nothing is drawn; the same test fails on the code before the fix.

## 5. After
The user plays again from a save at the start of the Two Lamps. The fog pan is not changed by this plan except where F14.8, F14.9 and F14.11 share code with it.
