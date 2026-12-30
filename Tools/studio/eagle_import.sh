#!/usr/bin/env bash
# Imports what eagle_fast.sh made and dresses it: bash Tools/eagle_import.sh
cd "$(dirname "$0")/.."
ONLY=tex ANIMALS=Eagle bash Tools/ue.sh -run=pythonscript -script=$(cygpath -m "$PWD")/Tools/import_animals.py
grep -E "LogPython: (Error|IMPORTED SK)" Saved/Logs/tool.log | cut -c30-160
bash Tools/rigs.sh eagle; grep -E "Error|Mesh faces" Saved/Logs/rig_eagle.log | head -5
REFRESH=Eagle bash Tools/looks.sh | tail -3
