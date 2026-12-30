# Analysis and improvement pass, 29 December 2026

Git: `main` and the tag `checkpoint-2026-12-29` hold the game as it was before this pass; everything below is on the
branch `improvement-pass`. To go back: `git checkout main`, then package again.

## 1. What the project is

- A C++ game on Unreal 5.9. The fight runs in one callback inside the physics step, 120 times a second (`Source/AnimalDeathmatch/Sim`).
  Player and CPU do the same thing: press keys. No animation is played; no CPU level has better numbers than the player.
- The game side (`Game`) only looks: it reads a copy of the fight once a frame and draws, films and voices it. The two
  threads meet in one locked mailbox. No data race was found.
- Working and complete: ten animals, injuries by region, bites, hooks, talons, death roll, charge, flight, X-ray, weather,
  three CPU levels, two players on one keyboard, rebindable keys, saved settings, packaging, about 2,500 automatic checks.
- Did not exist although the documents could be read that way: practice (the practice keys worked in real matches), a move list,
  pausing when the window loses the focus, voices for hurt animals, a slam that hurts, anything the bear could do with its hold key.

## 2. How it was judged

Four independent read-only audits (fight, CPU, presentation, stability), and measurement: the computer duels now write down
how each fight went, and `Tools/tale.py` adds that up. Before anything was changed, all animals fought each other in 220 fights.

## 3. Biggest weaknesses found, by priority

| | Weakness | Evidence |
|---|---|---|
| P0 | Leaving a match during slow motion left the title running at 2 to 22 % speed | traced; two audits independently |
| P0 | A dodge was decided anew up to 20 times a second, left and right by turns: the best CPU mostly stood still | traced |
| P0 | A running wolf "swung and missed" with every stride: a sound each time, and every CPU thought it was open | 84 misses a minute |
| P0 | A real match could be ruined by one wrong key: F5 threw the score away, F6 to F8 broke your own bones | traced |
| P1 | Quick key taps were lost in slow motion, just when a player mashes to get free | a step every 0.1 to 0.4 s |
| P1 | Nothing taught the moves | they were only in the README |
| P1 | At close range the CPU pressed forward and back at once and froze | traced |
| P1 | The easy CPU ignored whether a move made sense: hippos stamping on standing opponents, tigers hopping away | 62 of 99 and 113 of 315 moves |
| P1 | The bear had no move of its own, the kangaroo won 72 % of its fights | duels, animal data |
| P1 | The eagle's slam did no damage; a dropped victim paid its whole weight once per body part | trials |
| P1 | One knock to the head halved the brightness of the picture for some 25 s | measured on film: 78 to about 40 |
| P2 | Hitting the head that bites you did nothing; an animal knocked out while crouching leapt anyway; a graze used up a kick; the kangaroo's broken tail changed nothing | traced |
| P2 | The match began behind the closed wipe; rounds changed in plain view; the camera jumped 54 degrees when animals passed each other; no voices of pain; all sounds from the middle | traced |

## 4. What was changed

**For the player**
- **Practice** (character select, bottom left): nobody fights back, no score, the animal's moves on the screen, F5 to F8 work at once.
- **Moves** of every animal in your own keys, on the pause screen and on character select.
- Every tap counts, also in slow motion. F5 has to be pressed twice in a match. F6 to F8 only work in practice.
- The fight pauses when you switch to another window. Fullscreen by Alt+Enter is remembered. The last picks are remembered.
- The introduction waits until it can be seen, can be cut short with any fight key, and is shorter from the second round on. Rounds change behind the claw wipe.
- Both dead in the same instant is a draw and is fought again; before, the left one always lost. The winner no longer bleeds to death on the victory screen.

**Picture and sound**
- The camera swings over instead of jumping when the animals pass each other. In an X-ray it follows what is drawn, not the steps of the physics.
- A concussion still shows, but no longer blacks out the picture. Nothing is written over a breaking bone.
- Animals cry out when badly hurt or broken, and once when they die; not every time, and never over themselves. Falls sound deeper the heavier the animal.
- Sounds come from where they happen, at most five of a kind at once. Menu sounds no longer die out after a minute.
- Windows narrower than 16:9 no longer cut the animals off.

**The fight**
- **Bear hug** (hold C): it rears, throws both arms over the shoulders and crushes, once both paws have hold. A reach that closes on air, or being
  struggled out of, leaves it open. It is physics like everything else: two springs at the paws, chest against chest.
- Hitting the head that holds you, or the arm, loosens the hold. Mashing gets you up faster than holding keys down.
- The death roll only throws somebody who is really being turned. Knocked out while crouching: no leap.
- The eagle's slam hurts; a drop is paid once. Hauled at and bitten enough, it comes out of the air. Its buffet no longer fights its own wing beat.
- A kangaroo with a broken tail stands and kicks worse, and its legs can be hit during a kick. A graze no longer uses up a kick.
- Titanis' stumps no longer count as arms. Early beak and kick keys are not swallowed. In return its blows are a tenth softer.

**The CPU** (still only keys)
- One decision per threat, one direction per dodge, with a pause after it; aside to where there is room, along the edge instead of into it.
- Really backs off when it is too close; hits what it can reach when it cannot.
- Remembers from round to round what works against you, expects what has hurt it before, and repeats itself less.
- Uses more openings (dazed, turned away) and steps back from a crocodile that turns round.
- Easy level: no more pointless moves. An eagle caught on the ground fights with its feet.

**Under the hood**
- The build depended by luck on which files were compiled together: two used the same private names. Every file is compiled by itself now.
- If the physics ever came apart, the round is fought again instead of hanging. It has never been seen to happen.
- `test_all.sh` tells known failures from new ones, and notices runs that tested nothing and engine errors.
- New checks: hug (3), lost taps, practice, leaving during slow motion, one F5 only asks.

## 5. Results

**Balance**, best CPU on both sides, wins against all nine others:

| | Bear | Croc. | Wolf | Eagle | Gorilla | Hippo | Kangaroo | Lion | Tiger | Titanis |
|---|---|---|---|---|---|---|---|---|---|---|
| Before (36 fights each) | 50 % | 39 % | 42 % | 44 % | 47 % | 50 % | **72 %** | 44 % | 53 % | 58 % |
| After (72 fights each) | 51 % | 46 % | 51 % | 46 % | 51 % | 50 % | 54 % | 51 % | 51 % | 46 % |

Titanis was tuned on the same dice it was measured with, so its figure may be a little flattering. With 72 fights, a difference of up
to about 6 points either way is chance. The change to the death roll of light prey came after this measurement; it only touches the pair crocodile and eagle.

Tried for Titanis and taken back because it changed nothing: slower recovery (64 %), less stability (65 %), less blood (69 %). A weaker beak
worked (49 %) but broke its hook, so that went back as well.

**CPU levels**, each animal against its own kind, 80 fights a line: apex beats cub 75, apex beats brute 55, brute beats cub 67. Weakest steps:
apex over brute for the tiger (3 of 8), crocodile, wolf and eagle (4 of 8).

**Fights:** time in which nothing happens fell clearly for the hippo (16 to 5 %), the lion (18 to 6 %) and the kangaroo (13 to 10 %), and hardly changed for the others;
Titanis rose from 8 to 14 %. The wolf no longer "misses" at all (84 a minute before). No sound repeats itself like the death roll did, in 440 fights.
2 of 440 fights had no winner after 200 s (before: 1 of 220).

**Speed**, the packaged game before and after on this PC (Ryzen 7 9800X3D, Radeon RX 9070 XT), frames a second, average and slowest 1 %:

| Scene | Before | After |
|---|---|---|
| Gorilla v tiger, storm, 1440p, fight (two runs) | 154 / 134 | 152 / 131 |
| the same with heavy blood | 155 / 134 | 151 / 131 |
| the same two standing | 163 / 144 | 163 / 146 |
| Lion v hippo, clear, 1080p, fight | 237 / 200 | 228 / 192 |
| the same two standing | 235 / 202 | 233 / 201 |
| Character select, 1440p | 115 / 104 | 110 / 100 |

Not faster, and in fights 1 to 4 % slower; no frame over 10.3 ms anywhere. Standing scenes are unchanged and the graphics card is the limit, so the likely reason is that
the animals fight closer to the lens; that was not proven. Memory is unchanged (2.2 to 3.9 GB).

**Tests:** full suite 2,509 passed, 11 failed. Eight of those failed before this pass. Two are one trial of Titanis' downward strike, which judges a single swing:
over 236 such strikes in real fights it does 15.5 damage each. One is new: during a minute of both animals mashing at random the kangaroo's foreleg slipped 12.6 cm out of its
joint for an instant (12 allowed). The packaged game's own checks: 298 passed, 0 failed, all ten animals, menus, practice, hug and death roll; the control run fails as it must.
Sound: nothing clips, every kind of blow that could be measured is heard over the forest. In 440 fights a joint slipped more than 12 cm for an instant in 11.

## 6. Not verified

- **Nobody has played or listened to this version.** Controls, the CPU levels for a person, the hug's feel and the new cries were checked by tests, pictures and
  measurements of the recording only.
- Pausing on focus loss, the remembered Alt+Enter and the remembered picks were not tried by hand; automatic runs switch the first one off on purpose.
- The camera swing and the steadier X-ray were checked in code and on stills, not measured in motion.
- Other PCs, frame rates below 60, other window shapes than 16:9.

## 7. What is left, by priority

1. **P1: a gamepad.** Menus follow one, the fight does not. 32 actions need their own way of steering joints with sticks: a design task of its own.
2. **P1: a person's verdict** on the CPU levels and on flying and running. No measurement replaces it.
3. **P2: lopsided pairs.** Every animal is close to even over all opponents, but single pairs are not (7 or 8 of 8). Some of that is what makes them different.
4. **P2: joints slip for an instant** in about 1 fight in 40, mostly the lion's forelegs, now also seen on the kangaroo under mashing.
5. **P2: the wolf and the eagle circle each other** for almost half of their fight.
6. **P2: heavier prey is still tied to the tip of the crocodile's snout** in a death roll.
7. **P3:** a text size setting, separate volumes for voices and blows, more than one recording per sound, a second arena.
