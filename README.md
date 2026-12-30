# Animal Deathmatch (Unreal Engine 5.9)

A brutal, physics-driven animal fighting game where you control every joint. This is
the Unreal version; the Godot game in `C:\Users\chanc\AnimalDeathmatch` is the reference
for how it should behave and is never changed from here.

**To play:** double-click `Play.bat`. It starts the packaged game in `Packaged/Shipping` if there
is one, and the project through the Unreal editor program if not. Or open
`AnimalDeathmatch_UE5.uproject` and press Play.

Choose **PLAY**, your animal, its victim, then **FIGHT!** First to win two rounds. On the same
screen you choose the CPU's level (cub, brute, apex), a second player on the same keyboard, or **PRACTICE**: nobody fights
back, nothing is scored, and the animal's moves stay on the screen. **MOVES** on that screen, and the pause screen (Esc) in
any fight, list how the animal is played, in your own keys.

| Keys | |
|---|---|
| Q A / W S | left shoulder / left elbow |
| E D / R F | right shoulder / right elbow |
| U J / I K | left hip / left knee |
| O L / P ; | right hip / right knee |
| T G / Y H | neck / head |
| Space | hold to open the jaw, release to bite |
| Arrows | walk, rear up, lean down |
| N M, V, B | sidestep, leap (hold and release), turn round |
| C | hold on with the front paws (tiger, gorilla); the bear's hug; the lion's hooks; the hippo's head swing; Titanis' beak; the eagle's talons |
| Z X | tail (tiger, crocodile); Titanis' kick and stamp; the eagle's wings and talons on the ground |
| Tab, F1 | show the keys on the body, show the key cards |
| Esc | pause |
| F2 F4 F5 | two players, CPU level, start the match over (press F5 twice) |
| F3 | sliders for every physics and damage number |
| F6 F7 F8 | in practice only: break your own hind leg, foreleg, neck, to feel what it does |

**Bear.** Hold **C** up close: it rears, throws both arms over the other one's shoulders and, once both paws have hold, crushes it, until
the ribs go. Arms that close on air leave it open, and so does being struggled out of. Hitting an arm that holds loosens it.

**Kangaroo.** Shoulder keys Q and E throw straight punches that find the opponent by themselves; add W or R
for a hook. N and M slip to either side, Up sways back, Down ducks, each with a short quick step.
Hold **C** to rock back on the tail and let go to kick with both feet. A kick that hits nothing leaves
it open for more than a second.

**Dire wolf.** The arrows walk it, slowly. To run, work the feet: each foot has a key that reaches forward
and one that pushes back (front left Q A, front right E D, hind left U J, hind right O L), and a
pair that steps out and in (W S, R F, I K, P ;). Reach, then push; hind feet, then front feet. A long
reach before the push is what makes it fast. N and M steer while it runs. Both keys of a foot at once dig it
in: all four to brake, one side to swing round. All feet at once is slower than walking. F9 shows
speed, turning, how well the feet are placed and how much of the push is used. It kills by
bleeding: bites from the same place tear deeper.

**Lion.** Hold **C**: the claws come out and both paws reach. They only go in where a paw really strikes, and each
paw holds by itself. With a hook in, **walk back** to haul the other one off balance, or press **Up and walk
forward** to climb on and throw it down, and use **Space** to bite what you are holding. Struggling, a blow
on the arm that holds, twisting off it or too much distance gets free; torn out, the claws leave a long wound.
Let go of C to let go. Reaching from too far away closes on air and leaves you open for a moment.

**Hippopotamus.** It walks slowly and turns like a barge. Hold **Space** to open the mouth, let go to close it: the jaws
stop on whatever is between them and stay on. While something is in the mouth, hold **C** to shake it, until
the breath runs out. With the mouth empty, C draws the head back to one side (N or M chooses which) and swings it.
Hold **V** to load a charge and let go to run; it cannot turn once it is going, and a miss leaves it sliding for more
than a second. **Up** during a charge throws the whole body on top of them. **Up, then Down** stamps with both forefeet.

**Titanis, the terror bird.** The beak is an axe on a long neck. Hold **C** to draw it back, let go to strike. What
else is held says how: nothing for a hook over the top, **Down** for a hook straight down, **Up** for a thrust, **N** or **M**
for a sweep from that side. When the hook gets behind something, press **C** again and keep it: walk back to drag them off
their feet. **Space** clamps the beak shut on something. **Z** (hold, let go) kicks, **X** stamps on whoever is down. Hold **V** to load a
rush and let go to run; a miss leaves it open. It is the tallest animal here and weighs exactly what the gorilla does.
Its reach is its defence: once somebody is at its legs, the legs break.

**Haast's eagle.** On the ground it stands on its feet and its wrists, low, and the arrows walk it. It never flies by itself.
Tap **V** to spring up, then **V** again for every beat of the wings. A beat pressed while the wings are all the way up
carries it best; just holding the key works, but climbs less. In the air:

| Keys | |
|---|---|
| V | beat the wings |
| Left, Right, N, M | fly that way; N away from you, M toward you. It banks into the turn |
| Down | nose down, dive |
| Up | nose up: brake, or pull out of a dive. It needs height to pull out |
| C | hold: talons out, and shut on what they touch. Let go to drop it |
| C with V | lift. Light animals leave the ground, a sound bear or gorilla does not; hurt, bled out or already off its feet it might |
| C with Down | tear at it; when carrying, go down with it and slam it |
| Z | wing buffet; on the ground also **X**, a rake with both feet |

Without beats it glides down. Beating tires it, gliding and standing give the breath back. A hard blow in the air brings it
down, a broken wing keeps it there, and its bones are thin.

The crocodile's death roll: once its teeth hold on, press Up or Down (Z or X helps). When you are held, mash keys; a blow to the head of
whoever is biting you works the teeth loose as well. Down on the ground, mashing gets you up faster than holding keys down. All joint keys can be changed in **SETTINGS**, along with
volume, shake, blood, X-ray, weather, lightning flashes and graphics.

## Working on it

Run these in Git Bash from this folder.

| | |
|---|---|
| `bash Tools/build.sh` | compile the C++ (close the editor first) |
| `bash Tools/test_all.sh` | everything, all ten animals, in the jungle (about three minutes) |
| `bash Tools/live.sh menus` | walk through every screen in a window |
| `python Tools/tale.py [logs]` | how the fights of the last `matchups.sh` went: what did the harm, what missed, how long nothing happened |
| `bash Tools/ladder.sh`, `bash Tools/balance.sh 0 1 2` | CPU levels against each other; animals against each other |
| `bash Tools/check_shipping.sh` | test the packaged game itself |
| `bash Tools/clip.sh "gorilla tiger"` | how far skin goes through skin and ground, in poses, falls and fights |
| `bash Tools/skins.sh Gorilla` | repair a sculpted skin, sew up its cracks, make its fur, import it, fit its collision |
| `bash Tools/film.sh name 40 -Left=tiger -Right=bear` | record a fight to `Saved/Film/name.mp4` |
| `bash Tools/test.sh stand+walk` | only the bouts whose names start with these |
| `bash Tools/shots.sh fight_claw` | play a bout in a window, pictures go to `Saved/Shots` |
| `bash Tools/export_animal.sh Lion`, then `bash Tools/skins.sh Lion` | after changing a sculpt in `SourceAssets/workshop`: bake, paint, export, import |
| `bash Tools/bench.sh label bench_fight -Left=eagle -Right=bear` | frame times of a fixed fight, with 1% and 0.1% lows; `EXE=` a packaged game to measure that one |
| `bash Tools/trial.sh beak_ titanis "bear gorilla"`, `... fly_ eagle bear` | the two birds' own trials |
| `bash Tools/pair_trials.sh` | the lion's hooks and the hippo's jaws, charge and stamp, tried on two opponents each |
| `bash Tools/sound.sh` | record a fight without a sound from the speakers, and measure the mix |
| `bash Tools/package.sh Shipping` | make a copy that runs without Unreal, in `Packaged/` |
| `bash Tools/repeat.sh hurt_walk 3` | the same bouts three times, to tell a change from luck |

Rebuilding the content from the copied sources, in this order:

1. `Tools/import_animals.py` imports meshes, textures and sounds (`python Tools/make_fur.py <Animal>`
   makes the fur meshes it wants, `python Tools/make_feathers.py Eagle` the wings).
2. `bash Tools/rigs.sh` makes species and physics assets from `SourceAssets/data`. It overwrites
   `DA_<Animal>` and `PHYS_<Animal>`, not `DA_Tuning`.
3. `Tools/build_arena.py` makes the plain test arena and the Blueprints.
4. `bash Tools/jungle.sh` makes the jungle.
5. `bash Tools/looks.sh` makes every material on the animals. Run it last.

Documents: `MIGRATION_STATUS.md`, `FEATURE_PARITY_MATRIX.md`, `MIGRATION_TEST_RESULTS.md`,
`UE5_ARCHITECTURE.md`, `ASSET_MIGRATION_INVENTORY.md`, `KNOWN_ISSUES.md`, `PERFORMANCE_REPORT.md`, `IMPROVEMENT_REPORT.md`, `Docs/JUNGLE.md`. Pictures are in `Docs/Screenshots`, three recorded fights in
`Docs/Videos`.
