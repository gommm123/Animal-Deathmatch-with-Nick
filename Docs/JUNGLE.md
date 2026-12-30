# The jungle arena and its weather

How `L_Jungle` is made and what to know before changing it. `bash Tools/jungle.sh` rebuilds
it from nothing in about 25 seconds; `-onlylevel` leaves the materials alone, `-reimport` reads
the meshes again. The game mode sets weather, quality and flashes from the settings;
`AFightEffects` darkens it for an X-ray and lets it fall away behind heavy blows.

## Files

| Path | What |
|---|---|
| `Source/AnimalDeathmatch/Game/ArenaWeather.h`, `.cpp` | `AArenaWeather`: sun, sky, fog, haze, rain, storm, all arena lights |
| `Source/AnimalDeathmatch/Game/ArenaPlants.h`, `.cpp` | `AArenaPlants`: an actor holding up to three kinds of instanced scenery. The level needs it |
| `Tools/build_jungle.py` | meshes, noise, materials and the level. All shader text is in it |
| `Tools/make_skull.py` | models the temple skull into `SourceAssets/scenery/SM_Skull.glb` (plain Python, already run) |
| `Tools/jungle.sh` | runs `build_jungle.py` |
| `Tools/jungle_shots.sh` | pictures or live frame rate in the jungle, any weather |
| `SourceAssets/scenery/SM_Skull.glb`, `SM_Litter.glb` | two meshes Godot did not have as files |
| `Content/AnimalDeathmatch/Environments/L_Jungle.umap` | the level |
| `Content/AnimalDeathmatch/Environments/Jungle/` (whole folder) | its meshes, textures, materials |
| `Content/AnimalDeathmatch/Materials/MPC_Weather.uasset` | exactly `Wetness`, `Wind`, `Dark`, for your fur and skin |
| `Content/AnimalDeathmatch/Materials/MPC_Jungle.uasset` | the arena's own shared numbers; nobody else needs it |
| `Docs/Screenshots/jungle_*.png` | five pictures |

`SourceAssets/scenery` (the other glb files) and `SourceAssets/textures/T_Noise_*` must be there to rebuild.

## Good to know

- `SetWeather(n)` drifts there in 3 s; 0 changes one notch every 26 to 40 s with 9 s blends.
- `SetFlashes(false)` means no bolts and no flashes; `OnThunder` still fires, for far-off thunder.
- `SetQuality` sets renderer settings for the whole program, each with a comment, and hides small plants
  by the tags `Detail0` to `Detail3`. They stay set after leaving the level.
- The weather puts the fighters' meshes in lighting channel 1 as well as 0 when they appear, because its rim and fill
  lights touch only channel 1. A mesh component added to a fighter later misses those two lights.
- Torch lights are separate actors tagged `Torch`, so they stay lit when the camera hides the post.
- Undergrowth between the lens and the fight is pressed down by its material, not hidden by the camera.
- Command line: `-Weather=0..4`, and for pictures `-ArenaQuality=0..3 -ArenaDark=x -ArenaDrama=x -ArenaStrike=seconds`.

## Different from Godot, on purpose

- Greens, haze and bark are darker and muddier; storm and rain are exposed a little brighter.
- The temple has three steps instead of five and stands 4.5 m further left, and the skull is a new model:
  before, the canopy hid it from the fight camera.
- Trees and plants follow the same rules with different dice, so no single tree is where Godot has it.
- Puddles use Lumen reflections instead of a mirrored second camera.
- Sun shafts are cards, as in Godot. Volumetric fog adds torch glow and trunk shadows only.

## Speed

Frames a second, live, 1920x1080 in a window, RX 9070 XT, two bears (`stand`/`fight_claw`):

| Quality | Clear | Storm |
|---|---|---|
| 0 low | 202/206 | 200/204 |
| 1 medium | 144/151 | 145/147 |
| 2 high | 140/142 | 138/142 |
| 3 ultra | 134/138 | 125/126 |

## Known flaws

- Bolts are thin, and trees or the temple hide many of them; often you see only the flash.
- A lightning flash lights the whole wet floor evenly, which flattens it for a moment.
- Seen close, leaves are plain folded shapes, and the hedge behind is made of large ones.
- Near trees and stones vanish at once when the camera needs to see through them (that is `ClearView`); Godot faded them.
- Puddle reflections lose what is not on the screen: a fighter's reflection can be incomplete.
- Small plants, crowns and leaves cast no sun shadow, to keep the fighters evenly lit.
- In a full X-ray in rain the bone is clear but the flesh round it is very dark, darker than a quarter. To lighten it, raise
  the 0.25 in `Lit` and the 0.6 of the fill light in `AArenaWeather::Write`, or pass `SetDark` less than 1.
- Fireflies can show in front of the lens during an X-ray close-up.
- Quality 1 and 2 cost nearly the same here. Slower cards, other resolutions and quality 1 and 3 pictures were not tested.
