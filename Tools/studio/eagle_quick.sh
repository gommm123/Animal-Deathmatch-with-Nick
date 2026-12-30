#!/usr/bin/env bash
# Own helper: rebuild only the feather material and re-dress the eagle, then shoot.  REFRESH=Eagle reimports fur and feathers.
cd "$(dirname "$0")/.."
python - <<'P'
s=open('Tools/build_looks.py',encoding='utf8').read().replace('\r\n','\n')
a=s.index('SKIN = skin()'); b=s.index('def dress(mesh')
s=s[:a]+'''SKIN, TEETH, EYE, HAIR, BONE, GHOST = [unreal.load_asset(BASE + "/Materials/" + n) for n in ("M_AnimalSkin", "M_TeethClaws", "M_Eye", "M_AnimalFur", "M_XrayBone", "M_XrayGhost")]
PLUME = feather()
'''+s[b:s.index('# Sounds the first version')]+'unreal.log_warning("LOOKS done")\n'
s=s.replace('"Hippo", "Eagle"]','"Hippo", "Eagle"][-1:]',1)
s=s.replace('for k in ("Fur", "FurFar", "Feathers")]','for k in ("Fur", "FurFar", "Feathers", "Bones")]')
open('Tools/eagle_quick_looks.tmp.py','w',encoding='utf8').write(s)
P
bash Tools/ue.sh -run=pythonscript -script=$(cygpath -m "$PWD")/Tools/eagle_quick_looks.tmp.py -AllowCommandletRendering
grep -aE "LogPython: Error|LOOKS done|error X|Failed to compile Material" Saved/Logs/tool.log | grep -v LogInit | sort -u | cut -c1-300 | head -20
[ $# -gt 0 ] && bash Tools/eagle_studio.sh "$@"
