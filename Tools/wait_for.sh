#!/usr/bin/env bash
# Waits until a file holds a word, at most this many seconds, and shows its end:  bash Tools/wait_for.sh file word 100
for i in $(seq 1 $(( ${3:-100} / 2 ))); do grep -q "$2" "$1" 2>/dev/null && break; sleep 2; done; tail -${4:-12} "$1" | cut -c1-300
