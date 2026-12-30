# Feature parity: Godot to Unreal

Godot paths are under `C:\Users\chanc\AnimalDeathmatch\scripts`, Unreal paths under
`Source/AnimalDeathmatch`. Results behind every "tested" are in `MIGRATION_TEST_RESULTS.md`.

States: **Complete and tested**, **Implemented but untested**, **Partial**, **Not migrated**,
**Excluded** (on purpose).

"Tested" means a scripted run of the real game checked it, or, where it says *seen*, that
pictures of the running game were looked at. No person has played this version yet.

## Animals

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| Bear | `animals/bear_spec.gd` | `DA_Bear`, `PHYS_Bear`, `FBearTactics` | body as a physics asset, materials, fur | Complete and tested |
| Gorilla | `animals/gorilla_spec.gd` | `DA_Gorilla`, `FGorillaTactics` | the same; paw holds are new, see below | Complete and tested |
| Tiger | `animals/tiger_spec.gd` | `DA_Tiger`, `FTigerTactics` | the same; tail | Complete and tested |
| Crocodile | `animals/crocodile_spec.gd` | `DA_Crocodile`, `FCrocodileTactics` | own long body, sprawling legs, four tail links, death roll | Complete and tested |
| Any animal against any, itself included | `core/game.gd` | `UFightSession` | | Complete and tested: all ten pairings, both corners |
| Fur | `shaders/coat.gdshader` | `M_AnimalFur`, `Tools/make_fur.py` | strands as skinned ribbons | Complete, seen |

## Control and movement

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| 32 commands per animal, original keys | `core/controls.gd` | `Sim/AnimalActions.h`, `Game/AnimalSettings` | Enhanced Input, built from the saved keys | Complete and tested: every key of all three layouts |
| Rebinding, duplicates swap | `ui/settings_panel.gd` | `UAnimalSettings::Rebind` | | Complete and tested |
| Motors per joint | `animal/joint_motor.gd` | `FJointMotor` | Chaos motors with a torque cap, set 120 times a second | Complete and tested, four animals |
| Balance, falling, getting up | `animal/balance_controller.gd` | `FBalanceController` | | Complete and tested, four animals |
| Walking, sidestep, turning | `animal/gait_controller.gd` | `FGaitController` | | Complete and tested, four animals |
| Foot grip | `animal/footing_reflex.gd` | `FFootingReflex` | | Complete and tested |
| Leap and pounce | `animal/leap_controller.gd` | `FLeapController` | | Complete and tested, four animals |
| Crawling when the hind legs are gone | not there | `FGaitController::Crawl` | new | Complete and tested |
| Gamepad | not there | not there | | Excluded: the Godot game has none |

## Combat

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| Damage only from real contact | `combat/combat_system.gd` | `FCombatSystem` | contact callbacks | Complete and tested |
| Slashes, blows, body and head strikes, tail whip, shoves | same | same | | Complete and tested |
| Bite, hold on, tear free | `animal/bite_system.gd` | `FBiteSystem` | | Complete and tested |
| Hold on with the paws, pin | `animal/grab_system.gd`, tiger only | `FGrabSystem` | the gorilla can do it here too, and drives its prey back with it | Complete and tested, both |
| Death roll, dragging | `animal/bite_system.gd` | `FBiteSystem::Roll` | | Complete and tested |
| Knockdown, concussion, knockout | `animal/animal_health.gd` | `FAnimalHealth` | | Complete and tested |
| Ways to lose: bled out, knocked out, fatal injury, crippled | same | same | | Complete and tested: all four occurred |

## Injury

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| Regions, left and right apart; bruise, cut, flesh, bone | `combat/zone_injury.gd` | `FZoneInjury` | | Complete and tested |
| Hurt joints are weaker, slower, stiffer, later | `animal/joint_motor.gd` | `FJointMotor::Diagnose` | | Complete and tested against Godot's own numbers, four animals; the gorilla limps less than there |
| Loose broken paws, hanging jaw | jaw and weakness only | `FEndJoint` | paws are bodies of their own | Complete and tested |
| Blood, bruises, torn flesh stay where they landed | `model/blood_map.gd` | `FBodyPaint` | | Complete and tested |
| Slow-motion X-ray on real breaks only | `fx/xray.gd` | `AFightEffects`, `UAnimalLook` | | Complete and tested |
| Eyes glare, drift, droop and close | `shaders/eye.gdshader` | `M_Eye`, `UAnimalLook` | | Complete, seen |
| Blood off: gold instead | `core/settings.gd` | `UAnimalLook::SetGore` | | Complete, seen; torn flesh stays red, as in Godot |

## CPU opponent

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| Plays with the same 32 keys, no cheats | `control/ai_driver.gd` | `FAIDriver` | | Complete and tested |
| Own tactics per animal | `control/tactics/*.gd` | `FAITactics` classes | gorilla also wrestles | Complete and tested |
| Cub, Brute, Apex | same | `FAIDriver::SetSkill` | numbers retuned; see `MIGRATION_STATUS.md` | Complete and tested against each other; difficulty for a person is unknown |

## Game flow

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| Main menu over a live brawl | `ui/main_menu.gd` | `STitleScreen`, `AAnimalGameMode` | Slate | Complete and tested |
| Character select with live portraits, difficulty, mode | `ui/character_select.gd` | `SSelectScreen`, `APortraitStudio` | | Complete and tested |
| Arena choice | one arena, shown by name | the same | | Complete: there is one arena in both |
| Two players on one keyboard | `core/game.gd` | `UFightSession::bVersus` | | Complete and tested |
| Settings, saved | `core/settings.gd` | `UAnimalSettings` | | Complete and tested |
| Pause, restart, back to select or title | `ui/pause_menu.gd` | `SPauseScreen` | | Complete and tested |
| Match | one fight | `AFightMatch` | best of three rounds | Complete and tested |
| Result, rematch | `ui/result_panel.gd` | `AFightHud::Result`, `SResultScreen` | injuries in words and silhouettes, no score table | Complete and tested |
| Tuning sliders (F3) | `ui/tuning_panel.gd` | `STuningPanel` | cannot save its values to the project | Complete, seen; the slider effect itself was not measured |

## Arena, camera, picture

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| Jungle arena | `arena/jungle.gd` | `L_Jungle`, `Tools/build_jungle.py` | layout, all materials | Complete and tested |
| Clear, mist, rain, storm, changing weather | `arena/weather.gd` | `AArenaWeather` | | Complete and tested, all seen |
| Branching lightning, thunder arriving later | `arena/lightning_bolt.gd` | same | | Complete and tested; bolts are often hidden by trees |
| Wet ground, puddles, wet fur | `arena/puddle_mirror.gd` | Lumen reflections, `MPC_Weather` | no second camera | Complete, seen; a reflection can miss what is off screen |
| God rays, haze, torches, fireflies | shaders | `AArenaWeather` | | Complete, seen |
| Three-quarter fight camera, all animals | `match/fight_camera.gd` | `AFightCamera` | | Complete and tested |
| Things in front of the lens fade | `shaders/clear_view.gdshaderinc` | `AFightCamera::ClearView` | they vanish at once instead of fading | Partial |
| Shake, hit-stop, dust, tufts, splinters | `fx/fx_layer.gd` | `AFightEffects` | | Complete, seen |
| Four graphics levels | `core/settings.gd` | `AArenaWeather::SetQuality` | | Complete, speed measured; only low and high seen |

## HUD and sound

| Feature | Godot | Unreal | What had to be remade | State |
|---|---|---|---|---|
| Two corner silhouettes that show injuries | `ui/match_hud.gd` | `AFightHud::Silhouette` | | Complete and tested |
| No health bars, no meters, no numbers | | | the grip meter became words | Complete |
| Key cards and keys on the body | `ui/control_guide.gd`, `ui/joint_labels.gd` | `AFightHud` | | Complete, seen |
| All 22 sounds | `fx/sfx.gd` | `/Audio` | exported once, none replaced | Complete and tested by measuring a recording; nobody has listened |
| Sound of rain | not there | not there | | Excluded: the Godot game has none |
