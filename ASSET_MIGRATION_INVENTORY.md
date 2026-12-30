# Asset inventory

Sources are copies in `SourceAssets/`, exported from the Godot project into
`C:\Users\chanc\AnimalDeathmatch\ue5_migration`. The list of every file in the Godot project
is `ASSET_INVENTORY.md` in that folder. The Godot project keeps all its originals.

"Same file" = imported as exported. "Converted" = same content, other form. "Rebuilt" =
made again for Unreal from the Godot source. "New" = Godot had no such file.

New since the migration, not from Godot: `SK_Kangaroo`, `SK_Direwolf`, `SK_Lion`, `SK_Hippo`, `SK_Titanis`, `SK_Eagle` with fur or plumage (none on the
hippo), textures, roars, rigs and species data, sculpted with a copy of the Godot sculpting code in `SourceAssets/workshop`. All ten skins go
through `Tools/skins.sh`, which repairs seams and cracks; the untouched sculptures are the
`*_sculpted.glb` beside them.

## Animals (bear, gorilla, tiger, crocodile)

| Asset | From | How |
|---|---|---|
| `SK_<Animal>` body mesh and skeleton, four | `SK_<Animal>.glb` | same file |
| `SK_<Animal>_Bones`, four | `SK_<Animal>_Bones.glb` | same file |
| `SK_<Animal>_Fur`, three; a crocodile has none | `Hair_<Animal>_strands.obj` | converted by `Tools/make_fur.py` to skinned ribbons |
| `T_<Animal>_BC`, `_N`, `_ORM`, `_Masks`, sixteen, 4096 | the same | same file |
| `DA_<Animal>` species, four | `data/<animal>.json`, from `animals/*_spec.gd` | converted; differences in `data/unreal_changes.json` |
| `PHYS_<Animal>` physics assets, four | the same | rebuilt by the `BuildAnimal` commandlet |
| `DA_Tuning` | `data/game_numbers.json`, from `core/tuning.gd` | converted |
| `M_AnimalSkin`, `M_TeethClaws`, `M_Eye`, `M_AnimalFur`, and eleven instances | `hide`, `eye`, `coat`, `beast` shaders | rebuilt |
| `M_XrayBone`, `M_XrayGhost` | `bones`, `ghost`, `xray` shaders | rebuilt |

## Effects

| Asset | From | How |
|---|---|---|
| `M_BloodDrop`, `M_BloodSplat`, `M_Chip`, `M_Puff` | `fx_layer.gd`, `splat` shader | rebuilt |
| `MPC_Fight` | `lens` shader globals | rebuilt |
| three wound textures | `wound_textures.gd` | replaced: wounds are drawn from the blood map |

## Arena

| Asset | From | How |
|---|---|---|
| `L_Jungle` | `arena/jungle.gd` | rebuilt by `Tools/build_jungle.py`; same rules, trees not in the same spots |
| 14 plants, trunks, crowns, boulders | `ue5_migration/assets/scenery` | same file |
| `SM_Skull`, `SM_Litter` | made in code in Godot | rebuilt; the temple skull is a new model |
| `T_Noise_*` (broad, cell, rough and two normal maps) | exported noise | same file |
| 15 jungle materials and 21 instances | `ground`, `bark`, `rock`, `leaf`, `jungle_sky`, `haze`, `shaft`, `falls`, `pool` shaders | rebuilt |
| `MPC_Weather`, `MPC_Jungle` | shader globals | rebuilt |
| `puddle_mirror.gd` | | replaced by Lumen reflections |
| `L_TestArena`, `M_Arena*` | none | new: a plain arena for the physics tests |

## Sound

All 22 sounds in `Audio` are the Godot game's own, exported once from its synthesiser
(`fx/sfx.gd`): **same file**, none replaced, all in use.

## Interface

| Asset | From | How |
|---|---|---|
| Screens, buttons, key cards, silhouettes | `ui/*.gd` | rebuilt in code; there are no image files |
| Title lettering | Godot drew it in code with its built-in font | rebuilt in code with Roboto, so the letters look a little different |
| Live portraits | `ui/portrait_3d.gd` | rebuilt, `APortraitStudio` with `M_Backdrop` |

## Not migrated

| Asset | Why |
|---|---|
| `backup_2d`, `backup_art1`, `backup_fx1`, `backup_inj1` | older versions of the Godot game |
| `scripts/model/*_model.gd`, `sculpt.gd` | the sculpting code; its finished meshes are what was exported |
| `injury_response.csv` | copied for reference, not used by the game |
| concept drawings | inspiration only, by your decision; the finished models are the reference |

No placeholder stands in for a migrated asset.

## Left in the project but not used by the game

`Input/IMC_*` hold the original key layouts as assets; the game uses the 64 actions beside them
but builds its key map from the saved settings. The unused default materials that the importer
puts beside each mesh (`.../Materials`) are not packaged.
