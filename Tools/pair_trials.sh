#!/usr/bin/env bash
# The lion's and the hippo's own trials against two opponents each, side by side; short version printed.
#   bash Tools/pair_trials.sh ["hook"|"bulk"|""] ["bear gorilla"]
cd "$(dirname "$0")/.."
[ "$1" != bulk ] && { WIDE=420 bash Tools/trial.sh ${HOOK:-hook} lion "${2:-bear gorilla}" > Saved/t1.txt & }
[ "$1" != hook ] && { WIDE=330 bash Tools/trial.sh ${BULK:-bulk} hippo "${2:-bear tiger}" > Saved/t2.txt & }
wait; [ "$1" != bulk ] && grep -hE "FAIL|RESULT|==|INFO hook" Saved/t1.txt; [ "$1" != hook ] && grep -hE "FAIL|RESULT|==|INFO bulk|INFO [0-9]" Saved/t2.txt
