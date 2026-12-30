#!/usr/bin/env bash
# Rebuilds the damage materials. The four that the game code itself refers to cannot be
# rewritten in place while the code has them loaded, so they are made afresh.
cd "$(dirname "$0")/.."
rm -f Content/AnimalDeathmatch/Materials/{M_BloodDrop,M_Chip,M_BloodSplat,M_Puff,M_Backdrop}.uasset
bash Tools/ue.sh -run=pythonscript -script=C:/Users/chanc/AnimalDeathmatch_UE5/Tools/build_looks.py -AllowCommandletRendering "$@"
grep -E "LogPython: Error|LOOKS done|Critical error" Saved/Logs/tool.log | sort -u | cut -c1-200
