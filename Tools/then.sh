#!/usr/bin/env bash
# Builds, and only if that worked runs what follows:  bash Tools/then.sh "bash Tools/pair_trials.sh hook"
cd "$(dirname "$0")/.."
R=$(bash Tools/build.sh | grep -E "error|Result"); echo "$R"; [[ "$R" == *Succeeded* ]] && eval "$1"; echo THEN done
