#!/usr/bin/env bash
# Rebuilds the jungle arena: meshes, materials and the level L_Jungle.
#   bash Tools/jungle.sh              everything
#   bash Tools/jungle.sh -onlylevel   lay the level out again, leave the materials alone
cd "$(dirname "$0")/.."
ROOT=$(pwd -W 2>/dev/null || pwd)
LOGNAME_UE=jungle bash Tools/ue.sh -run=pythonscript -script="$ROOT/Tools/build_jungle.py" -AllowCommandletRendering "$@"
grep -E "LogPython: Error|JUNGLE done|Critical error|error X|Failed to compile|: error" Saved/Logs/jungle.log | sort -u | cut -c1-300
