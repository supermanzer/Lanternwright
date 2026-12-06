# R12: S05.7 acceptance, the reviewer's frame review of both Archive sites (2026-12-05)

Build: `main` at `cb4b445` (code unchanged since `11df55c`, tag `s05-b4`). `swift build -c release` complete; `--selftest` **2167 PASS, 0 FAIL**, exit 0. Frames rendered with `--screenshot` into the reviewer's scratchpad (not kept in the repo; every command is below) and each one was opened and looked at.

## Verdict
**Pass with three small notes.** Both sites read as what the plan says they are. Nothing blocks the user's playtest on legibility grounds, but notes 1 and 2 touch something a player must find or read to solve a puzzle (O1's collar, O2's inputs), so they go to builder A as a short phase (A11) first; the user is asked to play only after A11 merges (the playtest-timing rule).

## What was looked at, and what it showed
| Site / item | Views (`--view`, `--state`, `--clock`) | Result |
|---|---|---|
| I1 shelf bays | `ta-bays` with `--state bays` and none; `ta-bay1` with `bays`, `bayssour`, none | Five glyphs (cross, diamond, triangle, three bars, ring), no two alike, readable from the route. Warm = amber, sour = bright lime, dormant = dull tan with dark bells: all three clearly different. |
| I1 ledger room | `ta-ledger` (shut), `ta-ledger-in --state ledger` | Shut reads as a door in a stone wall. Open reads as somewhere to read (lamp, desk, stone, flagged floor, dim). The small wooden cross on the back wall is the "rod" and is ambiguous: could be decoration. Not a blocker; B's logic names the rod. |
| I2 bell pipes | `ta-pipe0` with `pipes10`, `pipes60`, `pipesagree` | The water column in the pipe visibly rises across the three states and the top ring glows at "agree". The level is readable and graded. |
| O1 orrery | `ta-orrery --clock 40`, `ta-orrery-top --clock 40` | Three arms in three colours (blue, pale green, peach), coloured stops on the dial edge match the windows. Reads as an instrument. **The collar is not legible as something to turn** (note 1). |
| O1 dome windows | `ta-windows` with `--state windows` and none | Dark = glass with crosshair; lit = blue / green / orange, unmistakable from 6 m. |
| O2 prism inputs | `ta-prism-inputs` with `windows`, `prismdark` | Lit: a bright white beam. Dark: a thin flat orange bar. **The ghost reads as a stick, not a dim light** (note 2). |
| S05.4 other site from the quay | `ta-quay-stacks`, `ta-quay-dome --state windows`, `ta-quay` | Bell mast, dome and spire are legible silhouettes in the haze; nothing says "play again"; foreground is mostly empty terrain (fog), as designed. |
| S05.4 vantage stations | `ta-vantage0-zoom`, `ta-vantage1-zoom` with `--clock 75 --state windows` | Zoomed from station 0: the three arms and the green and orange windows read. From station 1: the five glyph boards, the mast and the ledger door read. The best result of the review. |

## Notes (owner: builder A unless stated)
1. **The orrery collar has no affordance.** In `ta-orrery` and `ta-orrery-top` the collar is a thin brass band at the post's foot, easy to read as decoration, and the player has to find it to stop an arm (Q85, Q89 say nothing states the notch rule). Give it a handle or a lit notch ring that reads as turnable, still without text. Check the interaction prompt box matches (Q46, boxes follow props).
2. **The prism's "not yet" ghost looks like geometry.** `--state prismdark` shows a solid thin orange bar. Make it a dim, translucent beam (lower emissive, soft edge) so it reads as "not yet" and not "broken" (INSPECT, O2 row: "a ghost is clearly 'not yet', not 'broken'").
3. **Warm versus sour differs by hue only** (amber versus lime), a risk for red-green colour blindness. The bell's sound differs too, so low priority: add a second cue that is not colour (the sour glyph board dims, or the bell is slightly dulled), in the spirit of the M6 note on colour-blind-safe cues. Optional; take the default and log a Q if it is skipped.

## Not covered (so nobody assumes it was)
- **Sound**: judged only as numbers in the selftest. Nobody has heard the bells, beats, collar click, dormant tick or sluice sounds (Q65 and later).
- **In play**: no walk through either route by a person; the no-knowledge bot's 100 to 140 minutes (Q108) is the only timing evidence.
- Not rendered this time: the tide marks and gauges at the quays (A6, A9), the plate bars (A5), the sluice rooms' gates and the gallery drain, the tableau. Reviewed by their own builders' notes only.
- Page wording for the new sites (S05.5) is drafts only and awaits the user.

## Reproduce
`cd ~/Projects/games/lanternwright && .build/release/Lanternwright --screenshot <out.png> --view <view> [--state <s>] [--clock <n>]`; the view and state names are the ones in `docs/INSPECT.md`.
