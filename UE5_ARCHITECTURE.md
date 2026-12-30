# Architecture

Engine 5.9.0 (launcher build), native C++, Chaos physics, Lumen. Compiler: Visual Studio
2022 (17.14), Windows 11 SDK.

## The one idea

The skeletal mesh **is** the character. Every bone is a simulated body, every joint has a
motor, and nothing else moves the animal: no Character Movement, no animation, no Anim
Blueprint. The whole fight is worked out inside the physics step, 120 times a second,
whatever the frame rate.

```
keyboard -> AAnimalPlayerController -> AFightDirector -> mailbox -> FFightSim (physics thread)
                                                                     | each 1/120 s:
                                                                     |  1. read every body
                                                                     |  2. contacts -> FCombatSystem -> injuries
                                                                     |  3. each FAnimalSim thinks, sets motors
                                                                     |  4. Chaos solves
                                                                     |  5. contacts noted, foot grip set
camera, HUD, effects, match  <-  AFightDirector  <-  mailbox  <-  view + events
```

## Why not the ready-made systems

| Option | Verdict |
|---|---|
| Character Movement | Its capsule would be the real character and the body a decoration. |
| Physics Control component | No longer marked experimental in 5.9, but it is driven once per frame from the game thread, and pulls toward poses. We need motor speed and torque caps per joint per step. |
| SLERP joint drive | Read in the engine source: it ignores its torque cap, and does nothing if any axis is locked. Injury works by lowering that cap. |
| **Twist and swing velocity motors, set from a physics callback** | Used. Same model as the Godot game (speed target, torque cap), so its numbers carry over unchanged. |

Two engine traps worth remembering: a motor torque cap of **0 means unlimited**, and
joint limits are the same both ways, so an uneven range is made by turning the parent side
of the joint (`FJointMotor::ParentFrame`).

## Code

`Source/AnimalDeathmatch`

| Folder | What | Knows about Unreal objects? |
|---|---|---|
| `Data` | `UAnimalSpecies` (anatomy, joints, abilities), `UAnimalTuningAsset` (global numbers) | assets only |
| `Sim` | the simulation, physics thread only | no; plain C++ |
| `Game` | fighter actor, director, camera, input, HUD, match, effects, body paint | yes |
| `Bouts` | scripted bouts in the real world with the real physics | yes |

In `Game`, by job:

| Class | Job |
|---|---|
| `AAnimalGameMode` | which screen is up, and the way between them: `GoTo(Title, Select, Match)` behind a wipe |
| `UFightSession` | lives as long as the program: the ten animals, who was picked, one or two players, settings |
| `UAnimalSettings` | saved preferences and the three key maps |
| `AAnimalPlayerController` | keyboard to commands; Esc, Tab and the F keys; shows and removes screens |
| `AFightDirector`, `AAnimalFighter` | one pair of animals and their simulation |
| `AFightMatch` | rounds, result |
| `Menus.cpp`, `UiKit.cpp`, `APortraitStudio` | the screens (Slate), their look, the live portraits |
| `AFightHud` | silhouettes, key cards, words, result picture |
| `AFightCamera`, `AFightEffects`, `UAnimalLook`, `FBodyPaint` | what you see and hear of a fight |
| `AArenaWeather`, `AArenaPlants` | sun, sky, fog, rain, storm, all arena light; instanced plants |

`Source/AnimalDeathmatchEditor`: the `BuildAnimal` commandlet, which turns
`SourceAssets/data/<animal>.json` plus a mesh into a species and a Physics Asset.

Inside `Sim`:

| Class | Job |
|---|---|
| `FFightSim` | the physics callback; owns the animals; collects contacts, sets friction |
| `FAnimalSim` | one animal: bodies, motors, steering, joint keys |
| `FAnimalBody` | one body part, in the part's own space (X forward, Y right, Z up) |
| `FJointMotor` | one muscle: target, torque, and what injury does to it |
| `FBalanceController` | keeps the trunk upright with limited torque, falls, gets up |
| `FBoxerController` | only where `Weave` is set: slips, ducks, aimed punches, the kick off the tail |
| `FFootworkController` | only where `Footwork` is set: leg keys place and push single feet; speed and turning come out of the forces at each foot |
| `FBulkController` | only where `Charge` or `HeadSwing` is set: loading and running a charge, throwing the body up and down, stamping, swinging the head, shaking what is in the mouth, aiming the gape |
| `FGaitController`, `FFootingReflex`, `FLeapController` | walking, crawling and stride length, foot grip, leaping |
| `FAIDriver`, `FAISenses`, `FAITactics` | the CPU opponent; see below |
| `FEndJoint` | a paw or foot as a body of its own; see below |
| `FBiteSystem` | jaws: opens, must close on something real, holds, tears; the crocodile's death roll |
| `FGrabSystem` | paws that hold on and pin: tiger and gorilla; where `ClawHook` is set, claws that hook, haul and throw: the lion |
| `FBeakController` | Titanis: draw, strike four ways, hook behind something and drag it |
| `FLegStrike` | kick and stamp of Titanis, the eagle's rake with both feet |
| `FFlightController` | the eagle: spring, wing beats, bank, dive, stall, tumble, land; talons, lifting and dropping; breath |
| `Sim/BirdTactics.cpp` | how the CPU plays the two birds. The others know when something is overhead, and when it is coming down |
| `FCombatSystem` | contacts to blows, slashes, pounces, falls |
| `AnimalDamage`, `FZoneInjury`, `FInjuryState`, `FAnimalHealth` | damage arithmetic, regions, blood and brain |

Threads: the game and physics threads only meet in `FFightMailbox`, behind one lock.
Nothing in `Sim` may touch an actor or component.

## What is tuned where

| To change | Edit |
|---|---|
| Joint range, strength, speed, mass, shapes, bone strength | `SourceAssets/data/<animal>.json`, then `Tools/rigs.sh <animal>` |
| Where one animal differs from its Godot numbers (balance) | `SourceAssets/data/unreal_changes.json`, then `Tools/rigs.sh`. Editing `DA_<Animal>` by hand works until the next rebuild |
| Balance, walking, damage, bleeding for everyone | `DA_Tuning` |
| Spawn distance, sounds | `BP_FightDirector` |
| Framing, lens, three-quarter angle, zoom on hits | `BP_FightCamera` |
| Slow motion and X-ray on or off, effect meshes and materials | `AFightEffects` (make a Blueprint of it and choose it in `BP_AnimalGameMode`) |
| Rounds to win, starting CPU level | `AFightMatch` (likewise) |
| How each CPU level thinks | the table in `FAIDriver::SetSkill` |
| Default keys | the table in `Sim/AnimalActions.h`; players change theirs in the settings |
| The arena | `Tools/build_jungle.py`, then `Tools/jungle.sh` |
| Weather and light | the table of skies in `ArenaWeather.cpp` |

To try a number without editing anything: `-Tune=BadLegDrain:1.8+WalkSpeed:200`.

## How injury reaches the body

Each region (a paw, a hip, a neck) keeps bruising, cuts, torn flesh, bone stress and
fracture apart. `FZoneInjury` turns those into six answers: strength, speed, range,
looseness, trembling and delay. `FJointMotor::Diagnose` combines the regions either side of
a joint, then the motor's torque cap, speed and target change and its limits loosen. Leg
strength also decides grip, stride, push, balance and which way it leans. There is no
"injured" animation or state: the joint is simply weaker.

### Paws and feet

There are two of every paw. Whole, the limb's own capsule touches the world and the separate
paw body is a passenger on a locked joint. When the bones in it break, the contact callback
switches which of the two is solid and the joint is let loose, so the paw swings, folds under
weight and drags. What it touches is still felt by the limb that carries it
(`Carrier`, `IsSpare` in `FightSim.cpp`). A healthy animal behaves exactly as if this did not exist.

## The CPU opponent

`FAIDriver` runs on the physics thread, before the animals think, and does one thing: write
`FAnimalCommands`, the same 32 switches the keyboard writes. It has no other way to affect
the fight. It sees the opponent as it was one reaction time ago (`FAISenses` queues its looks),
picks a move (`FAITactics`: wind-up keys, strike keys, reach), and learns which of its moves
earn more than they cost. Levels differ in reaction, judgement, patience, guarding and
learning. A new animal needs a new `FAITactics`.

## What you see of an injury

Everything visual reacts to events and to the injury state. Nothing visual can start a hit.

| Piece | Job |
|---|---|
| `FBodyPaint` | a small 3D picture of blood, bruising, torn flesh and swelling in the pose the body was modelled in, 2.4 cm cells, laid out as slices in one texture. Skin and fur both read it. Blood runs with gravity. |
| `UAnimalLook` | fur, skeleton and ghost meshes on the same bones; up to four breaks; the dent and ripple of a blow |
| `AFightEffects` | flying blood, splinters, tufts, dust, stains, footprints; hit-stop; the X-ray moment; all sound |
| `Tools/build_looks.py` | the materials. The shader text is in that file, ported from the Godot shaders |

An X-ray moment needs a real blow that breaks a bone (a full look, about a second in slow
motion), or a hard one to the skull or body (a glance). `AFightEffects::Verdict` is the whole rule.

The fur is 78,000 ribbons (the 26,000 Godot strands and two lighter ones beside each) made by
`Tools/make_fur.py`. Unreal's own Groom was not used: it needs an Alembic file, and could not
read the blood map or open for the X-ray without its own shaders.

## The match

`AFightMatch`: intro, fight, finish, next round or result. It only switches commands on and
off, picks the CPU level and replaces the pair of animals between rounds. Tests that script
single bouts run without it.

## Special moves

They use the same bodies and contacts as everything else.

| Move | How |
|---|---|
| Paw hold and pin (`FGrabSystem`) | the Grab key; each front paw that really touches the other animal gets a spring to that spot, with a strength that struggling wears down. On a fallen animal it slows getting up |
| Claw hooks (`FGrabSystem`, `ClawHook`) | the Grab key puts the claws out and bends each arm to a spot on the nearest flesh worth having. A hook goes in only if that paw is really touching, has its claws out and its claws near the skin. Each paw then has its own spring, limited by paw and arm strength and by how deep the claw is. Time, struggling, twisting off, overstretching, blows on the arm and losing the feet all work it out (`Worn` keeps count); more than 34 cm from claw to hole tears it out through the skin. Hauling and climbing on push the held part through the hook and shake the other one's balance by leverage; it goes down only if its footing is gone |
| Solid jaws (`FBiteSystem::Pinched`, `SolidJaw`) | the hippo's lower jaw is a body like any other. Closing it on something thick is a bite when that thing is against the inside of the lower jaw and under the palate, at whatever angle that is; the mouth point lies halfway down the gape |
| Shake (`FBulkController`) | the neck swings side to side; each turn-round wrenches the held part by how fast the head was really going |
| Charge, body slam, stamp, head swing | forces through planted feet, and body weight behind the head or the forefeet (`Backing`). `FCombatSystem::Braced` counts part of the victim's own body as in the way, because it cannot move aside in time |
| Flight | the air pushes on each wing by how fast and at what angle that wing really moved since the last step (`FFlightController::Air`), so lift comes from the stroke and is lost with a broken wing, short breath or height under the canopy. A dive turns falling into going; pulling out needs height |
| Talons | they hold what they have touched with a spring of limited strength that hangs from the hips. Whether it leaves the ground is weight against lift: feet that still answer dig in (`Heft`). No animal is named anywhere |
| Beak | neck and head are swung by their own joints at a real place on the other animal (`FBeakController::Reach`). When the hook gets behind something it stays there and pulls, and the same pull acts on Titanis |
| Pounce | a leap with the paws ready to hold and the mouth open |
| Death roll (`FBiteSystem::Roll`) | while the teeth hold, the crocodile turns about its own spine; the held limb is wrenched each half turn and the prey is dragged off its feet |
| Tail | four links with motors; what they hit is a blow like any other |

## Adding another animal

Nothing in `Sim` or `Game` depends on which animal it is, except the CPU's `FAITactics` and
a few framing numbers for the portraits. Sculpt it in `SourceAssets/workshop` (`scripts/animals/<x>_spec.gd` for
bodies and joints, `scripts/model/<x>_model.gd` for the skin and skull), then `Tools/export_animal.sh` and `Tools/skins.sh`. Export mesh, bones, strands, textures and
JSON as for the others, run `import_animals.py`, `make_fur.py`, `rigs.sh` and `looks.sh`,
write an `FAITactics`, and add the name to `UFightSession::Order`.

The crocodile is not a stretched biped: its data has its own spine, short legs that sprawl
sideways and four tail links. The code only asks for a trunk, a neck, a head, a jaw and four
two-joint limbs.
