"""Imports animals (copies of the Godot exports) into the Unreal project: skin mesh and
textures, and the sounds. Fur, bones and materials come from build_looks.py.
Run: ANIMALS=Tiger,Gorilla bash Tools/ue.sh -run=pythonscript -script=C:/.../Tools/import_animals.py"""
import unreal, os
NAMES = [n for n in os.environ.get("ANIMALS", "Bear,Gorilla,Tiger,Crocodile,Kangaroo,Direwolf,Lion,Hippo,Titanis,Eagle").split(",") if n]
ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
SRC = os.path.join(ROOT, "SourceAssets")
BASE = "/Game/AnimalDeathmatch"

def task(path, dest, name=None):
    t = unreal.AssetImportTask()
    t.filename = path; t.destination_path = dest
    if name: t.destination_name = name
    t.automated = True; t.replace_existing = True; t.save = True
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([t])
    out = list(t.get_editor_property("imported_object_paths"))
    unreal.log("IMPORTED %s -> %s" % (os.path.basename(path), out))
    return out

for name in NAMES:
    here = os.path.join(SRC, name.lower())
    task(os.path.join(here, "SK_%s.glb" % name), BASE + "/Characters/" + name)
    if os.environ.get("ONLY") == "mesh":
        continue
    for n in ["BC", "N", "ORM", "Masks"]:
        task(os.path.join(here, "T_%s_%s.png" % (name, n)), BASE + "/Textures/" + name)
        tex = unreal.load_asset(BASE + "/Textures/%s/T_%s_%s" % (name, name, n))
        if n == "N":
            tex.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP)
            tex.set_editor_property("srgb", False)
        elif n != "BC":
            tex.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_MASKS)
            tex.set_editor_property("srgb", False)
        unreal.EditorAssetLibrary.save_loaded_asset(tex)
for f in ([] if os.environ.get("ONLY") else sorted(os.listdir(os.path.join(SRC, "audio")))):
    task(os.path.join(SRC, "audio", f), BASE + "/Audio")
for a in ([] if os.environ.get("ONLY") else unreal.EditorAssetLibrary.list_assets(BASE, True)):
    o = unreal.load_asset(a)
    unreal.log("ASSET %s %s" % (a, type(o).__name__))
