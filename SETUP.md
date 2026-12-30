# Setting the project up on another PC

This is an **Unreal Engine 5.9** project (Windows). It does not open in Godot; only the
sculpting workshop in `SourceAssets/workshop` is a Godot 4.8 project.

1. Install [Git LFS](https://git-lfs.com) and run `git lfs install` once **before** cloning. The
   models, textures and sounds are stored with it; without it you get tiny text files instead.
2. Clone the repository to a short folder path. The download is about 5 GB.
3. Install Unreal Engine 5.9, and Visual Studio with the workload "Game development with C++".
4. Double-click `AnimalDeathmatch_UE5.uproject`. Unreal says that modules are missing and offers to
   rebuild them: answer **Yes**. The first start takes a while, because it prepares all shaders.
5. Press **Play** in the editor.

`Play.bat` starts a packaged game from `Packaged/Shipping`. That folder is not in the repository.
Make it with **Platforms > Windows > Package Project**, or with `Tools/package.sh`.

## Paths to change in the tools

The scripts in `Tools` were written for one PC. Before using them, replace these in `Tools/*.sh`
(`package.sh` writes the first one with double backslashes):

| Written in the scripts | Replace with |
|---|---|
| `C:/Users/chanc/AnimalDeathmatch_UE5` | your copy of this repository |
| `/c/Users/chanc/Epic Games/UE_5.9` | your Unreal Engine 5.9 folder |
| `C:/Users/chanc/Downloads/Godot_v4.8-stable_win64.exe/...` | your Godot 4.8 program (sculpting only) |

`Play.bat` also expects Unreal in `%USERPROFILE%\Epic Games\UE_5.9` when there is no packaged game.

Before the workshop is used for the first time, let Godot prepare it once:
`godot --headless --path SourceAssets/workshop --import`

## Not in the repository

Unreal and Godot make these again by themselves: `Binaries`, `Intermediate`, `DerivedDataCache`, `Saved`,
`Packaged`, `Build/Windows/FileOpenOrder` and every `.godot` folder. The older Godot version of the
game, which some documents mention as the reference, is a separate project and is not here either.

Start with `README.md` for how the game is played and tested, `UE5_ARCHITECTURE.md` for how it is built,
and `KNOWN_ISSUES.md` for what is not right yet.
