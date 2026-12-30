#!/usr/bin/env bash
# Studio pictures: LABEL=r1 bash Tools/eagle_studio.sh open_top fold_side ...
cd "$(dirname "$0")/.."; s="$*"; LOGNAME_UE=studio SHOTS=${s// /,} bash Tools/ue.sh -run=pythonscript -script=$(cygpath -m "$PWD")/Tools/eagle_studio.py -AllowCommandletRendering
grep -aE "LogPython: (Error|Warning: (BONE|SHOT))|Critical" Saved/Logs/studio.log | cut -c30-200 | grep -v "LogInit" | sort -u | tail -${TAILN:-14}
