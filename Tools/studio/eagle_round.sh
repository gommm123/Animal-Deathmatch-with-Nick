#!/usr/bin/env bash
# Own helper: import skin+textures, quick looks with fresh fur and feathers, then studio shots.
cd "$(dirname "$0")/.."
ONLY=tex ANIMALS=Eagle bash Tools/ue.sh -run=pythonscript -script=$(cygpath -m "$PWD")/Tools/import_animals.py
REFRESH=Eagle bash Tools/eagle_quick.sh "$@"
