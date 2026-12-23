# F12: tenth playtest (notes #142-#159), the Archive's missing puzzles, and the way to an ending

Written 2026-12-23. **Status: approved 2026-12-23** (section 5 records the user's answers).

## 1. What the playtest showed
The player opened the three gates, drained the gallery and reached the end of what is built without knowing it.

| Cause | Notes |
|---|---|
| P03 retired the shelf and dome puzzles and left their rooms standing, empty | #152, #153, #154 |
| The drain has no visible payoff and nothing says where to go | #156 |
| A solved Archive could not be re-entered, so page 15 was lost (fixed, F12.1) | #159 |
| The story stops at page 15 ("to the", then nothing) with no next world | the user, 2026-12-23 |

## 2. New puzzles (P03 rules apply unchanged: one law, still water keeps its level, joined water shares it)
Order: three gates, drain, **Ledger Lift** (shelves), **Chain Lamp** (dome). Each one's answer points at the next.

### 2.1 The Ledger Lift (the room of shelves; #152)
- **See:** Maren's ledger rests on a shelf carriage that rides a float. A carved line on the reading desk shows where the carriage must stop.
- **Machine:** the lift column has no sea inlet. Two side columns do, each with a sea valve and a link to the lift. Pipes run in plain view.
- **New use of the law:** the desk line (0.70) is not a level to shut a column at. The player has to work out that two different heights joined settle half way (for example 0.90 and 0.50), choose both, and then join them. The stone gate already showed halving.
- **Wrong answers:** the carriage visibly stops above or below the line. Links and valves reopen; nothing is lost.
- **Reward:** the torn lower half of Maren's last page, and a drawing of the dome with one pin's height marked. Page 13 and the margins of the books carry the clue.

### 2.2 The Chain Lamp (the dome; #153, #154)
- **See:** the empty brass pedestal becomes a lamp on a float, in a well, under the chain map. The last, unnamed pin has a lamp bracket and no height.
- **Machine:** the well is piped to the columns already met.
- **Use of the law:** bring the well to the height from the Ledger drawing by joining water from three columns shut at chosen levels. Everything needed has been taught.
- **Consequence:** the lamp lights the chain pin by pin, and the last light leaves the dome toward the lighthouse. That light is the invitation to the finale.

### 2.3 How they get built
1. Grey-box first: columns, pipes, carved lines, no art. The user plays it before any art is made. The Archive has twice been solvable by bots and unreadable to a person.
2. P03 rule 7 stranger test before the user sees it.
3. `route_solved` moves from the third gate to the Chain Lamp. The new puzzles unlock on `ti_drained`, so existing saves (including the user's) get them.

## 3. Moving forward to an ending
S02 plans three more worlds after the Archive (Salt Flats, Drift, finale), each about the size of the Glass Wood.

| Option | What it is | Trade-off |
|---|---|---|
| A. All of S02 | Salt Flats, Drift, finale | The fullest story; the longest wait before anything resolves |
| **B. One finale world (recommended)** | "The Lamp at the End of the Chain": the Long Fog is reconstructed there from physical evidence, Maren's lantern is found (her fate left ambiguous, S02 decision 3), and all three endings happen there | One more world to a resolved story; interference is its law; the Drift is dropped and the Salt Flats folds in |
| C. Epilogue on Varrow | The Chain Lamp's light returns to the lighthouse and the endings play out there | Smallest; the Long Fog stays mostly told in pages |

For any option: every world's plan names its law first, is grey-boxed and played before art, and **ends by showing the player where to go next**.

## 4. Tasks
| Id | Notes | Task | State |
|---|---|---|---|
| F12.1 | #159 | The lens and doorway lead back into a solved Archive | done |
| F12.2 | #156 | After the drain, the gallery door and page 15 are plainly the next thing (sight line, light, sound); until the finale exists, one closing line says the built story ends here | ready |
| F12.3 | #144, #145, #146 | Audio: no outright dissonance as tones fade; check the Glass Wood chimes against the island's `ToneTable` pitches (minor and unresolved are fine) | ready |
| F12.4 | #143 | Glass Wood: beam and pane colours match the three stone glyphs again | ready |
| F12.5 | #149 | Valves turn slowly, with weight and sound; the water starts when the wheel does | ready |
| F12.6 | #150 | The chain map's corner stands proud of the curved dome wall; seat it | ready |
| F12.7 | #142 | The stones wake on an interaction at the quay, not on arriving | ready |
| F12.8 | #151 | Sluice doors show the water they hold back | ready |
| F12.9 | #157, #158 | Return lenses: the unwalked sibling's quay lens stays dark; the islet lens says where it goes before it takes you | ready |
| F12.10 | #155 | The tableau lanterns are tied to a clue, so the wall pictures read as that night | ready |
| F12.14 | | Change the Archive chain map (section 5) | ready |
| F12.11 | #152 | Ledger Lift (2.1), grey-box then art | approved |
| F12.12 | #153, #154 | Chain Lamp (2.2), grey-box then art | approved |
| F12.13 | | Plan the finale (option chosen in section 3) | approved |

Liked, keep as they are: #147 (the second stone pattern), #148 (tide gauge values).

## 5. The user's answers (2026-12-23)
1. Puzzles: "delegate the tasks of building those puzzles." Grey-box first, as in 2.3.
2. Ending: "let's try out one more new world (make sure to change the map in the tide archive first). I can test to see if that is too simple or makes sense. We can always add on from there." That is option B. Do not design it so that more worlds cannot be added after it.

**F12.14** (before the finale world is built): the Archive's chain map, and page 14's words about it, show the chain as Varrow, the Archive and one further stand, not a long run of unknown pins.
