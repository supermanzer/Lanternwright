# F13: the finale world, "The Two Lamps" (working name)

Written 2026-12-23 for F12.13. **Status: proposal, waiting for the user. Nothing here is built.** It follows P03 (one law per world) and the user's choice of one more world (F12 section 5). Open choices are Q180 to Q185 in `docs/OPEN-QUESTIONS.md`.

## 1. Summary (no spoilers)

**The place.** A white salt flat under shallow, very still water, at first light, with mist at the edges. It is smaller than the Glass Wood: about 125 m from the landing to the far end, against about 485 m of path there.

**The law.** *Where two ripples meet, they add. Crest on crest, the water leaps. Crest on trough, it lies still.* Everyone has seen this in a pond or a bath. Everything in the world runs on it.

**What you do.** Lamps on floats dip in the water and send out rings. You can do two things to a lamp: lower it into the water or lift it out, and slide it along a short rail. That is the whole control set, and it never changes.

**What happens.** You see the law in a small stone basin, where nothing is asked of you. You use it to open a gate and to make a path across the water. Then you use it to find out what happened on the night of the Long Fog, from marks that night left behind. Then you finish the story.

**The ending.** The story resolves in this world. What became of Maren stays open, and neither sibling turns out to be the villain. The route you chose at the lighthouse still matters. There are no cutscenes, no voices and no way to lose.

**What you would be testing.** Three machines, five pages, one control scheme. It is deliberately simple, and section 9 lists ways to make it harder without rebuilding it. Grey-box first, as with the Archive puzzles.

**To decide whether to build it, you can stop here.** Three of the questions can be answered without spoilers:
- Is a world this small and simple the right test?
- Is "The Two Lamps" an acceptable name?
- May loose salt gather into a walkable path in about eight seconds? It is the one thing here that is faster than nature.

---

# SPOILERS FROM HERE ON

Everything below gives away the puzzles, the Long Fog and the endings.

---

## 2. The law, exactly

| Thing | Rule |
|---|---|
| Beat | Every lamp dips once every 3 s, always together. A brass shaft, in plain view, joins the two lamps of each pan, so the player can see why. |
| Ring | Crests are 8 m apart. Rings do not weaken inside a pan. |
| Two lamps | At any point, compare the distances to the two lamps. Equal, or different by whole rings: the water leaps. Different by half a ring (4 m), or one and a half: it lies still. |
| Strength | `abs(cos(pi * (d1 - d2) / 8))`. 1 is a full leap, 0 is still. One lamp alone gives 0.5 everywhere, so **one lamp never makes a still line.** |
| Salt | Loose white crust floats on the brine. Moving water shakes it away. It gathers and knits along a still line in about 8 s, and breaks up when the line moves. |

**Why it is believable.** Real two-source ripples behave this way, and light crust on moving water does drift to the quiet places. Rings 8 m apart every 3 s travel at 2.7 m/s, which is the speed of shallow waves in 0.72 m of water. So the pans are 0.72 m deep, which is also deeper than the 0.4 m a player may wade (`Player.minGround`). The path is needed for a visible reason.

**How it is seen.** Low down, ripples are hard to read, so the player always operates lamps from a raised stone point looking along the pan. The rings are drawn as bright bands on the white floor. **This legibility is the main risk, and the first thing the grey-box must prove.**

**How it is heard.** Only by loudness: a bell rocked harder rings louder. There are no sour or beating tones (notes #124, #145, #146). A bell also swings visibly, so nothing depends on hearing.

## 3. The place

North is -Z. South is where the player arrives.

```
              far bell on its mast       (0, -30)
                      |
   F O G   P A N      |   44 m long, 44 m wide
                 hull outline            (0, -8)
                      |
 Ilse's stand ---- upper point ---- Oren's stand     z = 14, lamps at x = -10 and +10
                      |
                 gate and stair          (0, 36)
   F I R S T   P A N  |   24 m long, 28 m wide
      lamp ------ lower point ------ lamp            z = 60, lamps at x = -4 and +4
                      |
                teaching basin           (0, 78)
              /                \
   Ilse's landing (-14, 92)    Oren's landing (14, 92)
```

* Each "point" is a stone promontory between the two lamps, with water on both sides. The rails run back (south) along it, with five notches 2 m apart: 0, 2, 4, 6, 8 m back.
* The upper point stands about 4 m above the fog pan, and the lower point about 1.5 m above the first. **Each has a stair down its tip** to a stone foot at water level, 4 m wide, 2 m out from the lamps' line. Every correct road starts at that foot (0.9 m off centre in the first pan, 1.0 to 1.4 m in the fog pan).
* Oren's side of the fog pan has the last few trees of the Glass Wood standing in salt. Page 8 said: "I will be waiting where the wood ends."
* Both routes have the same machines. Each arrives on its own side, reads its own voice, and slides its own sibling's lamp in the first pan (the other lamp there is fixed). The pan is symmetrical, so the answer is mirrored and the same gate serves both.

## 4. The way in

| Step | What the player sees |
|---|---|
| Chain Lamp lit (F12.12) | The last light leaves the Archive's dome toward the lighthouse. |
| Archive to Varrow | The existing return lens at the quay. **Once the Chain Lamp is lit it brings the player out in the lighthouse's lens room**, where the light went, facing the new lens. Today it sets them on the islet, facing the lens to the Glass Wood, and that is where the player was lost before (#158, #159). |
| Already on Varrow, or coming back later | The path lanterns flare one after another toward the lighthouse, and its beam rests on the door (both exist: `LanternChain`, `BeamSignal`). The door is already open and the stair leads only to the lens room. |
| Lighthouse lens room | The dull lens already on the collar (`lh_next_lens`) is now lit, and is the only new light in the room. Prompt: "Touch the new lens". It works on both routes. |
| Why a separate lens | The old lens and doorway still lead back to the Archive (F12.1). The unchosen exit stays sealed. |

F12.2's line saying the built story ends here goes away when this world ships.

## 5. The machines

### 5.0 The basin (harmless; no goal)
- **See:** a stone bowl, 6 m across, on the path from either landing. Two small floats hang over it. One is already dipping and sending out rings. White grains drift on the water, evenly spread. The other float is hooked up.
- **Do:** "Lower the float." The rings cross. Within seconds the grains gather into clear lines where the water has gone still.
- **Do again:** "Lift the float." The lines dissolve.
- **Learn:** two sets of rings make still lines, and salt gathers there. One set does not.
- Nothing opens and nothing is counted. (Scale model: rings 1 m apart, a dip each second, water 0.1 m deep.)

### 5.1 The gate and the salt road (first pan)
- **Visible problem:** water too deep to wade. Straight across is a stair, closed by a gate. The gate hangs from a heavy float that sits in the water at its foot.
- **Do:** lower the two lamps, and slide the near sibling's lamp along its rail.
- **Hidden solution, in two halves at the same spot:** the gate's float needs the water to **leap**. The road to the stair needs the same water to **lie still**.

| Lamp set back | Water at the gate float | Where the salt road ends on the far shore |
|---|---|---|
| 0 m | 1.00: the float rises, the gate lifts and latches | 14 m to one side, against the pan's edge |
| 2 m (as found) | 0.72: the float stirs, not enough | 6.8 m to the side, against a wall |
| 4 m | 0.02 | **at the stair** |
| 6 m | 0.69: stirs, not enough | 6.2 m to the other side |
| 8 m | 1.00: also lifts the gate | 12.5 m to the other side |

- **Wrong answers explain themselves:** the float visibly rises part way; the road visibly ends too far left or right, and each notch swings it about 6.5 m.
- **Either half may come first.** The gate latches for good. If the player walks the road first they meet a closed gate with its float lying slack in the still water, which names the other half.
- **Learn:** sliding a lamp moves the lines, and the same place can be made to leap or lie still. A lamp a whole ring back (8 m) is as good as one not moved at all.
- **Consequence:** seen from the lower point: the gate lifts, then a white road knits itself across the water.

### 5.2 The night of the Long Fog (fog pan)
- **Visible problem:** a big still pan. Down the middle runs an **old ridge** of hard grey salt, worn down by the years until its crest is 0.5 m under. It shows plainly through the clear water, grey on the white floor, but it is too deep to stand on anywhere (a player may wade 0.4 m). It is the same shape as the roads the player has just made. Half way along, it bends round an empty outline of a boat's hull, just as deep. In the middle of the outline a lantern stands on a block of salt, clear of the water, still showing a faint light. Far off at the end is a great bell on a mast.
- **As found:** both lamps lifted, Ilse's 2 m back and Oren's 4 m back.
- **Do:** lower one lamp. The far bell begins to toll, softly. Lower the second. Now slide either lamp until the new white road lies on the old grey ridge.
- **Solution:** the lamps half a ring (4 m) apart. The road then runs down the middle, through the hull, to the mast. **At that moment the bell stops.**

| Lamps differ by | Water at the hull | Water at the bell | Nearest road passes the hull by |
|---|---|---|---|
| 0 m | 1.00 | 1.00 | 4.9 to 6.4 m |
| 2 m (as found) | 0.74 to 0.75 | 0.72 | 2.7 to 3.3 m |
| **4 m** | **0.09 to 0.12** | **0.03 to 0.04** | **0.3 to 0.4 m** |
| 6 m | 0.58 to 0.59 | 0.67 | 2.1 to 2.3 m |
| 8 m | 0.98 | 1.00 | 4.7 m |

- **Six of the 25 settings work, and they look alike.** In three Ilse's lamp is the one farther back, in three Oren's is. From 12 m out to the bell the two kinds of road lie within 1.3 m of each other, and the old ridge is wider than that. Nearer the point they differ by up to 3.3 m, and there the ridge has worn away.
- **Consequence:** the player walks out along the still line to the hull and takes the lantern. "Take Maren's lantern."
- **No short cut:** wrong roads also cross this pan. So a road is walkable 1.0 m wide, and it is the only thing in the pan a player can stand on: not the old ridge, the hull's outline or the lantern's block. The lantern sits 0.3 m above the water, its box is at most 0.15 m in half-size (reach is measured to the box), and its reach is 1.7 m from the eye, not the usual 3.5 m. From a right road it is at most 1.46 m away. From the nearest wrong one (6 m apart) it is at least 1.84 m.

### 5.3 The bell that must ring (the ending)
- **Visible problem:** back at the upper point, the player holds Maren's lantern. The cradle on their own sibling's lamp is open and empty. The far bell hangs silent, because the lamps still cancel there.
- **The marks:** a crossbar behind the bell carries two plain brass marks, one low and one high. The bell's tail is lit, so its swing can be read from the stand. One lamp alone swings it exactly to the low mark (0.50). Two lamps in step swing it exactly to the high mark (0.98 to 1.00). This is the Archive's habit again: a thing must stand *at* its line, not near it.
- **Law:** a silence made by two lamps has three clean answers: stop one, stop the other, or bring them into step. Those are the three endings (section 7). Anything between leaves the swing visibly between the marks.

## 6. The Long Fog, from physical evidence

The player reconstructs it from things they can point at. No page before the ending states the conclusion.

| Evidence | What it proves, by the law already learned |
|---|---|
| The old ridge exists | Salt gathers only on a still line, and one lamp cannot make one. **Both lamps were lit that night.** |
| Two worn places in the salt, one at each stand, footprints facing the water | Both siblings stood here, for a long time. She **did** follow. He **did not** leave. Both famous claims are wrong. |
| A small reed at each stand that nods when the *other* lamp dips | Each could tell the other was there. |
| The hull's outline lies on the still line | Where the boat lay, the two lamps cancelled. No signal reached it. |
| Lift either lamp, and the bell tolls | **Either lamp alone would have reached her.** |
| Both kinds of half-ring setting fit the ridge | It cannot be known whose lamp was out of place. Each was right by its own rule. They were wrong only for each other. |
| The mooring rope is coiled, not cut or torn; the lantern was set down upright, still burning; the outline is empty | Someone, or something, took the boat off after the salt had formed. Nothing says who, when or where to. |

**Both siblings stay defensible.** Each came, lit a lamp and stayed. **Each left something out:** they knew the other was across the water, waited to be found, and did not say so. That replaces S01's harsher private secrets (she dimmed the lamp; he saw the boat and did not turn back), which no page in the game has used. See Q181.

**Maren stays ambiguous** (S02 decision 3). No body, no farewell, no confirmation. Every line about her fate is a belief.

## 7. The endings

The act is always the same: **Maren's lantern is in the cradle** of your own route's lamp, that lamp is in the water, and the bell's swing stands on a mark for two beats (6 s). The bell is in view from the stand. The other sibling's cradle is visibly shut, as their exit is.

| | Ilse's route | Oren's route | Third (either route) |
|---|---|---|---|
| Lamps when the bell is on the mark | Hers alone in the water | His alone in the water | Both in the water and in step (0 or 8 m apart) |
| Bell | Soft, on the low mark | Soft, on the low mark | Full, on the high mark |
| World | The mist draws back. Varrow's lamp answers on the horizon and holds. The trees on Oren's side go dark. | The lantern's light runs out past the mast. A new light answers far beyond it. Varrow's lamp, behind, goes out. | Both horizons are lit, near and far. Both lamps go on dipping. |
| What it costs | The chain holds, and he stays on the far side | The way opens, and she stays at a lamp that no longer answers | Neither sibling can leave the other again, and the pair needs a keeper: the player |
| Closing page | Oren's, with what he left out | Ilse's, with what she left out | Both hands |

- **Off the marks, nothing ends.** The swing itself says which way it is wrong:

| Lamps in the water | Swing | What the player sees and hears |
|---|---|---|
| Both, 4 m apart | 0.03 to 0.04 | Bell hangs still: below both marks |
| Both, 2 m or 6 m apart | 0.72 or 0.67 | Bell rings, swinging past the low mark and short of the high one |

- **The order does not matter.** The lantern may go in first. It then burns low until the swing reaches a mark, and the player goes on moving lamps. Sliding, or lifting the other lamp, with the lantern in place completes the ending.
- **The player's own lamp cannot be lifted while it holds the lantern.** The prompt there is "Lift the lantern out". So the other sibling's lamp alone can never end the game on this route, though its bell still swings to the low mark.
- **If the player's own lamp is lifted**, its cradle hangs out of reach and offers no prompt.
- **The 6 s hold is also the warning.** The lantern brightens through it, and any change stops it.
- **The third ending is never mentioned.** S02 section 8 asked for something noticed, not told. A player who remembers the first gate already knows how to make water leap. Its old conditions (the other sibling's solution in three of four worlds, three contradictions settled) no longer exist, so the act itself is the only condition. The high mark is the one hint, and nothing explains it. See Q182.
- **Afterwards:** the closing page, then one quiet line inviting a new game with the other choice. The ending is saved, the world stays walkable, and nothing resets.
- **Room to add on:** every ending leaves something farther out: an unlit stand seen past the mast when the mist lifts (Ilse), or a light beyond it (Oren, third). Nothing calls this the end of the chain.

## 8. How the player knows where to go

There is no guide light in this world. The path is short, and each thing faces the next.

| At | What points onward |
|---|---|
| Varrow | Section 4: the player comes out facing the lit lens |
| Landing | One paved path, and the basin's moving rings at the end of it, about 20 m away |
| Basin | The first pan lies directly behind it, with the closed gate straight ahead across the water |
| Lower point | Two lamps in reach, one shaft joining them; the gate's float hangs from the gate by a visible chain |
| Gate open, road made | The road itself, from the foot of the point's stair to the gate's stair |
| Top of the stair | The upper point opens on the fog pan: old ridge, hull and lantern, bell, all in one line of sight |
| Upper point | The same two lamps, rail and shaft as before |
| Bell stops | The new road runs from the foot of the point's own stair to the only lit thing on the pan, Maren's lantern |
| Lantern taken | The cradle at the player's own stand glows in answer, back along the road and up the stair |
| At the cradle | The silent bell straight ahead, and its two marks |
| Leaving early | The arrival lens at the landing stays lit and leads to Varrow; progress is kept |

**It cannot be soft-locked.** Every lamp's notch, and whether it is lifted, is saved, so a road is still there after loading. Lamps work only from the south shore of their pan, so a road never breaks under the player. The first pan's gate latches. Every setting can be undone.

**All the prompts:** "Touch the new lens" (on Varrow), "Lower the lamp", "Lift the lamp", "Slide the lamp ‹ ›", "Take Maren's lantern", "Set Maren's lantern here", "Lift the lantern out", "Read the page", "Return through the lens" (the basin says "float"). Each appears only when it does something.

## 9. Size, cuts, and how to add on

**Harder later, without rebuilding:** nine notches instead of five; start the fog pan with a wider mismatch; a second hull on a different still line; a pan whose lamps have different ring spacing.

| Cut from S02 | Why | How it could come back |
|---|---|---|
| **Salt Flats** as its own world | Folded in: its law and the Long Fog are this world | Nothing to restore |
| **The Drift** (darkness, light that only partly passes, a pocket come loose) | A second law and a second world before anything resolves | Beyond the far bell: the light that answers in Oren's ending is its lantern |
| **The Lamp at the End of the Chain** as its own world | Its endings happen here | A later last stand; the three endings here would then become three ways of travelling on |
| "Two solutions per puzzle", fork against lens | Private per-device rules were what players could not follow (P03) | One sibling-only puzzle per route, using this same law |
| Different puzzles per route (#106) | Size. Here the routes differ in landing, voice, which lamp slides, and ending | The same sibling-only puzzle |
| Shadow-play tableau, and three Long Fog entries in the Notebook | The salt itself is the evidence; #155 found the tableau unclear | The Notebook can take the claims "She stayed home" and "He went on" |
| Varrow changing after the ending | A second world's worth of states | A flag per ending already allows it |

## 10. Build order (after the user approves)

| Id | Task | Accept |
|---|---|---|
| F13.1 | The rule as pure code (strength, still lines, salt), with no world | Selftest reproduces both tables above for every setting, on both routes |
| F13.2 | Grey-box: terrain, pans, basin, lamps, rings, roads. No art, no pages | Frames from both points: a person can see which way a road misses, and whether the bell's swing is on a mark, from the stand 44 m away. **If rings, roads or marks cannot be read, stop and report** |
| F13.3 | Entry lens, saves, gate, hull, lantern, cradle, three ending states | Bots finish all three endings, on both routes where allowed, from a save made at every step; only the six right settings let the lantern be taken, tested by a bot that tries every surface it can reach, not only the roads; only the swings on a mark end the game; no setting strands the player |
| F13.4 | Stranger test (P03 rule 7) on frames and prompts only | The stranger can say what to try next at every row of section 8, and state the law in their own words after 5.1 |
| **Stop** | **The user plays the grey-box** | |
| F13.5 | Pages, evidence props, closing states | Wording approved by the user first |
| F13.6 | Art, light, sound | The usual frame and audio review |

**Depends on:** F12.12 (the Chain Lamp sends the light), and F12.14 (the map shows one further stand; that stand is this world). **Page 14's new words must not have either sibling say they do not know that stand:** both stood there on the night of the fog. Today Ilse writes "pins I do not know". Leaving it unnamed is fine. F12.11's reward is the torn lower half of Maren's last page. For this plan to hold, that text must not say what became of her or which sibling was at fault. It would help if it said she was making for *two* lights.

**Risks, worst first**
1. Rings and roads may not read at eye height. That is why the points are raised and why F13.2 can stop the work.
2. A road of salt in eight seconds may feel impossible, as the light through stone did (#139). The basin shows it first, small.
3. The fog pan is one click from its answer in two of the four possible directions. It may be too easy. The user asked to test exactly this.
4. The third ending may be found by accident, since the lamps are in step whenever they are level. If so, start stricter, or accept it.

## Appendix: page drafts (applied word for word 2026-12-23, F13.5; the wording is the user's to change, Q185)

Pages 16 to 19 are in the voice of the player's route. Page 20 is the closing page, and the only one that says what happened.

**16, the landing.**
- *Ilse:* "Salt, and a sheet of water over it, and no wind at all. He has been here. There is a float hung up beside the basin the way he hangs everything, as if he meant to come straight back."
- *Oren:* "White to the edge of the world, and the water so flat I was sorry to step near it. Someone has scrubbed the basin and hung the second float up to dry. I know only one person who would tidy a pond."

**17, the lower point.**
- *Ilse:* "Two lamps on one shaft. They cannot help but keep time. He would have hated that."
- *Oren:* "One shaft, two lamps. Move one and the whole water changes its mind."

**18, the upper point.**
- *Ilse:* "My stand, and the salt worn down in front of it. I had forgotten how long I stood."
- *Oren:* "My stand, where the wood ends. The salt is worn through to the stone. It did not seem so long at the time."

**19, the hull.**
- *Ilse:* "Her lantern, set down level, as she taught me to set one down. The rope is coiled. I will not write what I think that means."
- *Oren:* "Her lantern, still lit, and the rope coiled beside it. People who are lost do not coil rope. But I would think that, wouldn't I."

**20, closing (written by the other sibling).**
- *Oren, on Ilse's route:* "I told you she would not follow. That night the water at my stand was moving before my own lamp was wet. I knew the beat. She taught it to me. I thought: she is here, she will come round the shore and find me. So I stood and waited to be found. I should have told you that first."
- *Ilse, on Oren's route:* "I told you he left me. I did not tell you I went after him, as far as this shore, and lit a lamp. Something was already moving in the water. I knew whose it was. I could have called across. I counted his beat until morning, and went home, and wrote that he had gone."
- *Both, third ending:* "We were half a ring apart. *(hers)* That is all it was. *(his)* I will have to stay where she can find me. *(hers)* And I will have to move the lamp when he asks. *(both)* Someone must keep the two of us in step. We thought it might be you."
