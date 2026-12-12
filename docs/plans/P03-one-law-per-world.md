# P03: one law per world (puzzle design rules, and the Tide Archive rebuilt on them)

Written 2026-12-12 from the user's notes #129-#132, #136, #138, #140, #141 ("The steps to take in this island make much less sense than either Varrow or Glass trees"). The user could not finish the Tide Archive. Builds on P01 and P02; where they differ, this wins.

## 1. Why the Archive failed
| Cause | Evidence |
|---|---|
| Devices with no law behind them: fork, pipe, collar, ring, windows each have their own private rule | #130, #141 |
| The game offered actions that could not happen: the other sibling's collar and ring prompt and do nothing; "hold the fork" with no rod; "take the lens" with nothing visible | #127, #134, #136, #138 |
| The order of steps lived only in the guide light | #131, #132 |
| Invisible rules about where you may walk as the water moves | #129 |
| Verified as *solvable* (bots that read the code), never as *understandable* | S05 acceptance: 2171 PASS, and the player stopped |

P02 asked for a new verb and channel per puzzle. That bought variety and lost coherence. Variety now has to come from applying one law in new ways.

## 2. Design rules (copy into DESIGN.md as section 2a)
1. **One world, one law.** Each world runs on one physical law a player already half knows. It is first shown harmlessly, cause and effect in one view; then used; then used in a way that needs thought. Solving the world's puzzle means the player can state the law.
2. **Never offer what cannot happen.** A prompt appears only if the action visibly does something now. A prompt names only objects the player holds or can see. A thing you take is visible before and gone after. The other sibling's machines carry no prompt at all.
3. **The world carries the sequence.** Pipes, worn paths, cables, carvings and sight lines lead from a clue to its machine. A guide light is a rescue after a demonstrated wrong attempt, never the plan.
4. **Every attempt answers, and says which way it was wrong** (too high, too low; not yet, not at all), by eye and ear, within 1 s.
5. **The consequence is seen from where the player stands.**
6. **Difficulty is deduction**, not searching for a hotspot, not timing under about 5 s, not an order nobody can infer.
7. **The stranger test.** Before a puzzle ships, a reviewer that has not read the code or plans gets only frames and prompt texts in play order and must say what it would try next and why. If it cannot, the puzzle is not done. Bots prove solvability only.

## 3. The Archive's law: still water keeps its level; joined water shares it
Glass columns open to the sea rise and fall with the tide. A **valve** shuts a column: the water stays where it was. Two joined columns settle to one level between them. The column's pipe **sings by the air above the water** (higher water, shorter air, higher note): the pitch law Ilse's pipes already use (`IlseTones`).

| Step | What the player meets | What it teaches or tests |
|---|---|---|
| T. Teaching column, on the landing, on the path from either quay | A tall column, water visibly following the sea, humming; a brass scale; one valve. No goal | Watch it move; shut it, the water and note stay; open it, they rejoin the sea |
| G1. Tide gate's column | The gate's lintel carries a small carved column with its water line HIGH (0.90 of the tide) | Shut the valve as the water reaches the line. The gate unlatches and lifts in view |
| G2. Wind gate's column | Carved line LOW (0.20) | The same law, waiting for the other end of the tide |
| G3. Stone gate's column | Carved line at 0.45. **This column has no sea inlet**: it is dry. Brass pipes, each with a link valve, run visibly to the G1 and G2 columns | Join it to the full column: the water halves, to 0.45. Joining the low one gives 0.10, visibly too low, which explains itself |
| Drain | Third gate open | The gallery drains, seen from the gate; page 15, chain map and tableau as now |

* **No order.** Any gate may be answered first (G3 needs G1's water, which the world shows: it is dry and piped to them). Gates latch open; nothing ever resets; every valve can be reopened.
* **Tolerance** +-0.06 on the level (about 6 s of tide near 0.90). Wrong level: the column holds, the gate stays shut, the gate's carved line and the water are both in view; audio gives the sour interval (slow beats nearly right, fast beats far).
* **Joined rule (exact):** a group of joined columns follows the sea if any member's sea valve is open, else holds the mean of its members at the moment of joining. So filling G3 through an open neighbour and shutting the link at 0.45 is also a solution: it is the same law.
* **Sibling expression (same logic, different sense).** Ilse: the gate answers to the note; the column's hum and the gate's reed beat against each other. Oren: each column carries a float with a mirror; a shaft of light meets the float and lands on the gate, climbing and falling with the water, on the gate's eye at the right level. Both routes get both readouts in the world where cheap; the route decides which one is prominent.
* **Everything required is on dry ground** above high water (#129). No required interaction is in a wadeable or floodable room. The sluice rooms stay as scenery behind the gates.
* **Retired from the path** (hidden, no prompts; code kept until the user has played this): fork and lens pick-ups, shelf-bay catalogue, rod, bell pipes, orrery collar, dome windows, prism ring, tide-mark counting. The stacks and dome stay as places.
* **No guide light in the Archive** (#131, #132) except after the drain (to the gallery door), per rule 3. Path lanterns stay.
* **Saves:** a save from the old Archive with `ti_drained`/route solved stays solved; otherwise gates and columns start fresh.
* **Pages:** pages 11 and 13 state the old order and tools. Replace only the sentences the new puzzle makes false, list old and new verbatim in OPEN-QUESTIONS, update the pins.

### 3.1 Interface between the builders (names are fixed; change only by agreement on board topic `ownership`)
```
// World/WaterColumns.swift (builder A)
ArchiveLayout.column(_ i: Int) -> SIMD3<Float>     // 0 teaching, 1 tide, 2 wind, 3 stone
WaterColumns.targets: [Float] = [_, 0.90, 0.20, 0.45]   // index by column; 0 has none
WaterColumns.seaValvePoint(_ i) -> SIMD3<Float>    // i in 0...2 (column 3 has no sea valve)
WaterColumns.linkValvePoint(_ k) -> SIMD3<Float>   // k 0: joins 1<->3, k 1: joins 2<->3
WaterColumns.build(into scene:, device:)
WaterColumns.set(_ scene, _ i, level: Float, shut: Bool, agree: Float)   // water height, valve pose, readout glow
WaterColumns.setLink(_ scene, _ k, open: Bool)
```
Builder B owns the rules (`Game/ColumnPuzzle.swift`), prompts, saves, gate opening (`ArchiveProps.gateName`, existing) and drain.

## 4. Later
Once the user has played this: one sibling-only puzzle per route, each another use of the same law (candidates: a float that carries a lamp up to a high ledger; a column whose water is the counterweight of a bridge). Later worlds: name the law first, then the puzzles.
