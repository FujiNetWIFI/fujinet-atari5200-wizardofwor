#!/usr/bin/env bash
# run_lag.sh -- the interception proof: START on the title and the stick in
# the dungeon at the same frames on SOLO builds with d = 0 and d = 14. The game
# must answer each exactly 14 ticks later on the second: every input reaches
# the sim through the rings, none around them.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE"
h=$(SECS=90 emu/run.sh build/wow_lag0.a52 lag 2>/dev/null | grep '^LAG')
l=$(SECS=90 emu/run.sh build/wow_lag.a52 lag 2>/dev/null | grep '^LAG')
echo "$h" | sed 's/^/lag: d=0  /'
echo "$l" | sed 's/^/lag: d=14 /'
ok=1
for what in start stick; do
    dh=$(echo "$h" | awk -v w=$what '$2==w {print $8}')
    dl=$(echo "$l" | awk -v w=$what '$2==w {print $8}')
    if [ -n "$dh" ] && [ -n "$dl" ] && [ $((dl - dh)) -eq 14 ]; then
        echo "lag: $what answered 14 ticks later through the rings"
    else
        echo "lag: FAIL -- $what: expected a 14-tick difference"; ok=0
    fi
done
[ $ok = 1 ] && echo "lag: PASS" || exit 1
