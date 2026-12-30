# Migration status

Last updated 28 December 2026.

**Everything the Godot game has is in the Unreal game and has been tested by script, and four
animals it never had: the kangaroo, the dire wolf, the lion, the hippopotamus, Titanis and Haast's eagle.** One thing is weaker than in Godot, listed
under Partial. What nobody has done yet is play it: how it feels and whether the CPU suits a person
is unknown.

"Tested" means the running game was checked by a script, not that code was only written. The
numbers are in `MIGRATION_TEST_RESULTS.md`, the feature by feature list in
`FEATURE_PARITY_MATRIX.md`.

## Complete and tested

| Area | |
|---|---|
| Ten animals | bear, gorilla, tiger, crocodile, kangaroo, dire wolf, lion, hippopotamus, Titanis, Haast's eagle; each with its own body, joints, CPU tactics, fur or scales; any against any |
| Kangaroo | stands on two feet and a tail; straight punches that aim, hooks, combinations; slips, ducks and sways that move the head out of the way; a two-footed kick; its own CPU |
| Dire wolf | every foot placed and pushed by its own keys: running, steering, braking, dodging sideways and turning come out of that; bites that bleed and tear deeper in the same place; its own CPU |
| Lion | claws that come out when wanted and hook only where a paw really touches; each paw holds by itself; hauling, throwing and biting from the hold; struggling, blows, twisting and distance get free; a mane that swings; its own CPU |
| Hippopotamus | more than twice the weight of the others; a solid jaw that opens 82 degrees, clamps on what is between it, crushes and shakes; charge, body slam, stamp and head swing; turns and stops slowly; its own CPU |
| Titanis | tallest of all, exactly the gorilla's mass; a beak that hooks, thrusts, sweeps, comes straight down, catches and drags; kick, stamp, rush; long legs that break; its own CPU |
| Haast's eagle | flight from real wing strokes with keys of its own: spring, beat, bank, dive, brake, land; four points on the ground; talons that hold what they touch; lifting by weight against lift, dropping, slamming, buffet and rake; 406 real wing and tail feathers that fold and bend; its own CPU |
| Clipping | bodies touch themselves; collision fitted to the skin; soles lie flat; neck seams joined; cracks in four skins sewn; chin stops at the chest; the X-ray lens stays out of bodies |
| Controls | every joint by its own key, Godot's layouts, rebinding, two players on one keyboard |
| Movement | standing, falling, getting up, walking, sidestepping, turning, leaping, crawling |
| Combat | claws, blows, bites, shoves, pounces, paw holds and pins, tail strikes, death roll; only from real contact |
| Injury | regions left and right apart; hurt joints are weak, slow, stiff and late; loose paws, hanging jaw; blood stays where it landed; X-ray on real breaks |
| CPU | three levels, the same 32 keys as a person |
| Game flow | title, character select, settings, pause, best of three rounds, result, rematch |
| Arena | the jungle, with clear, mist, rain, storm and changing weather |
| Camera, HUD, sound | corner silhouettes, no health bars; all 22 original sounds |
| Packaged game | starts, plays and passes its own tests without Unreal; 142 to 155 frames a second, 106 to 116 while the dire wolf gallops |

## Partial

| | |
|---|---|
| Things in front of the lens | vanish at once; in Godot they faded |

## Implemented but untested

| | |
|---|---|
| Medium and Ultra graphics | measured for speed, pictures not looked at |

## Not migrated, blocked

Nothing.

## Intentionally excluded

Gamepad and rain sound (Godot has neither), the score table on the result screen (numbers;
injuries are told in words), the older game versions in the `backup_*` folders.

## Changed from Godot on purpose

- The gorilla can hold on with its paws. In Godot only the tiger could.
- Best of three rounds; Godot fought one.
- A broken paw or foot is a loose weight, and an animal without hind feet crawls.
- A paw being raised no longer grips the floor. In Godot it stuck for up to half a second.
- Each CPU level was retuned, because with Godot's numbers they came out nearly equal here. Cub
  rests longer and guards less, Brute is a little sharper, Apex rests and closes in differently.
- Animal numbers changed for balance: `SourceAssets/data/unreal_changes.json`.
- The death roll wrenches harder, so that crocodiles can finish each other.
- `BadLegDrain` is 1.5, not 1.15, so a shattered foot makes it stumble here too.
- Shoulders swing sideways about the middle of the arm's range, so a half-raised arm can reach across.
- The camera may back off to 19 m, not 11.5: a crocodile is long.
- The jungle is a little darker, and trees do not stand in the same spots.

## Added after the migration

- Kangaroo and dire wolf, sculpted with a copy of the Godot game's own sculpting tools
  (`SourceAssets/workshop`), with new roars from the same synthesiser.
- `BoxerController` and `FootworkController`: two small parts beside the others in `Sim`, switched
  on by numbers of the species (`Weave`, `Footwork`), not by its name.
- Self-contact, fitted collision (`FitFlesh`), ankles that give, `Tools/skins.sh`, `Tools/clip.sh`.
- Late in a long fight exhaustion decides it, for both alike.

- Lion and hippopotamus, sculpted the same way, with voices from `Tools/make_roars.py`. The lion's hooks are part of
  `FGrabSystem`, the hippo's jaws of `FBiteSystem`; `FBulkController` is new. Switched on by `ClawHook`, `Charge`,
  `HeadSwing` and `SolidJaw`.
- Character select shows two rows of five, and its portraits load their full textures.

## The Godot project

Untouched, checked file by file again on 28 December: all 770 files are identical to before the migration. Keep it as the reference.
