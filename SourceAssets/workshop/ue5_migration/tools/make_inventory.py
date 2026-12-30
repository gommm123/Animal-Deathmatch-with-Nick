"""Writes ASSET_INVENTORY.csv (every file) from what is on disk. Run from anywhere.
The verdicts are rules by folder and type, written down here so they can be argued with."""
import csv, os
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ANIMALS = ("bear", "gorilla", "tiger", "crocodile")
GD = "GDScript, this file is the source"

def owner(p):
    low = p.lower()
    for a in ANIMALS:
        if a in low or (a == "crocodile" and "_croc" in low) or (a == "gorilla" and ("_gor" in low or "gskull" in low)): return a
    for k, v in (("scripts/animal/", "all animals: body and movement"), ("scripts/combat", "combat and injuries"), ("scripts/control", "CPU and input"), ("scripts/model", "character models"),
                 ("scripts/fx", "effects and sound"), ("scripts/arena", "arena and weather"), ("scripts/match", "camera and match"), ("scripts/ui", "menus and HUD"), ("scripts/core", "settings and tuning"),
                 ("tests/", "tests"), ("tools/", "tools"), ("screenshots/", "record of progress"), ("audio/", "sound"), ("scenery/", "arena"), ("textures/", "wounds and surfaces"), ("ui/", "HUD"), ("briefs/", "design briefs"), ("reference", "visual references")):
        if k in p: return v
    if p.startswith("shaders/"):
        n = os.path.basename(p)
        return "character rendering" if n.split(".")[0] in ("beast", "hide", "coat", "eye", "outline", "deform", "bones", "ghost", "ghost_back", "xray") else ("effects" if n.split(".")[0] in ("haze", "lens", "splat") else "arena and weather")
    return "project"

def verdict(p):
    """-> (reusable as is, what it needs, editable source)"""
    e = os.path.splitext(p)[1].lower(); n = os.path.basename(p)
    if p.startswith("ue5_migration/"):
        if e == ".glb" and "characters" in p: return "Candidate: checked outside Unreal only", "Import test; resculpt for release", "scripts/model/ (code), re-export with ue5_migration/tools"
        if e == ".glb": return "Candidate: placeholder", "Import test; replace for release", "scripts/arena/plant_kit.gd"
        if "characters" in p and e == ".png": return "Candidate: checked outside Unreal only", "Normal map is DirectX style; ORM and Masks are not sRGB", "Painted by ue5_migration/tools/paint.gdshader"
        if n.startswith("Hair_"): return "No", "Curves: Blender to Alembic to Groom", "models/*_coat.res"
        if "/audio/" in p: return "Yes, as stand-ins", "Replace for release", "scripts/fx/sfx.gd (formulas)"
        if "/ui/" in p: return "PNG yes; SVG through a vector tool or import", "Split regions for tinting", "The SVG itself"
        if "/textures/" in p: return "Candidate", "Wounds: decals. Noise: optional", "wound_textures.gd, noise_bank.gd"
        if "/data/" in p: return "Yes, as data to read", "Load into Data Assets", "Written from the game by export_rest.gd"
        if "/references/" in p: return "Yes, as reference", "Nothing", "Copy; original kept in place"
        if "/tools/" in p: return "Not for Unreal", "Keeps the exports repeatable", "This file"
        return "Yes, document", "Nothing", "This file"
    if p.startswith("backup_"): return "No", "History only", "2D game and earlier versions"
    if p.startswith("screenshots/"): return "Yes, as reference", "Nothing", "Rendered by tests"
    if p.startswith("reference/"): return "Yes, as reference", "Nothing", "Only this image; no layered original"
    if p.startswith("models/"): return "No: Godot-only format", "Already exported to ue5_migration", "scripts/model/ (code). No DCC file exists"
    if e == ".uid" or e == ".import": return "No", "Godot bookkeeping", "Generated"
    if p.startswith("shaders/"): return "No", "Rewrite in HLSL or material nodes from its formulas", "This file"
    if p.startswith("scripts/animals/"): return "Numbers yes, through data/*.json", "Data Asset", GD
    if p.startswith("scripts/combat/"): return "No", "Port to C++, rules unchanged", GD
    if p.startswith("scripts/model/") or p.startswith("scripts/arena/"): return "No", "Rebuild; read for intent", GD
    if e == ".gd" and p.startswith("tests/"): return "No", "Rewrite as Automation tests", GD
    if e == ".gd": return "No", "Rewrite in C++ from its design", GD
    if e == ".tscn" or n in ("project.godot", "tuning.tres"): return "No", "Rebuild", "This file"
    if e == ".md": return "Yes, document", "Nothing", "This file"
    if n == "icon.svg": return "Yes", "Export to PNG or ICO", "This file"
    return "No", "Godot tooling", "This file"

rows = []
for d, dirs, files in os.walk(ROOT):
    rel = os.path.relpath(d, ROOT).replace(os.sep, "/")
    dirs[:] = [x for x in dirs if x not in (".godot", ".git", "__pycache__")]
    for f in sorted(files):
        p = f if rel == "." else f"{rel}/{f}"
        if f == ".gdignore" or p in ("ue5_migration/ASSET_INVENTORY.csv",): continue
        rows.append([f, p, os.path.splitext(f)[1].lstrip(".") or "none", owner(p), *verdict(p), os.path.getsize(os.path.join(d, f))])
with open(os.path.join(ROOT, "ue5_migration", "ASSET_INVENTORY.csv"), "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f); w.writerow(["Asset", "Location", "Format", "Belongs to", "Directly reusable in Unreal", "Conversion or rebuilding", "Editable source", "Bytes"]); w.writerows(rows)
print(len(rows), "files listed")
