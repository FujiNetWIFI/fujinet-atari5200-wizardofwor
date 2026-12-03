#!/usr/bin/env bash
# run_keys.sh -- the match's key rules, asserted on values (a SOLO build with
# a scripted key sequence per seat, d = 2; ticks are when each went down):
#   title: the guest's START (100) does nothing, the host's # (150) does not
#     make it one player, the host's * (200) makes 5 lives, the host's START
#     (300) starts the game
#   play: the guest's PAUSE (1000, 1200) pauses and resumes; its * (1400),
#     START (1500), # (1600) and RESET (1650) do nothing; the host's PAUSE
#     (1700, 1900) pauses and resumes; the host's * (2100) quits to the title
#     (where the host's fuzzed fire starts a game again)
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE"
SECS=200 emu/run.sh build/wow_keys.a52 keys 2>/dev/null | grep '^K' > build/keys.out || true
cat build/keys.out | sed 's/^/keys: /'
python3 - <<'PY'
import re, sys
ev = [l.split() for l in open("build/keys.out")]
fails = []
def need(c, m):
    if not c: fails.append(m)
starts = [(int(e[1]), e) for e in ev if e[2] == "START"]
need(starts and all(t >= 300 for t, e in starts), "the game started before the host's START")
need(starts and starts[0][0] < 330, "the host's START did not start the game")
if starts:
    e = starts[0][1]
    need(e[4] == "5", "lives are %s, not 5 (the host's *)" % e[4])
early = [t for t, e in starts if t < 2100]
need(len(early) == 1, "the game started %d times before the host's * (a guest START counted)" % len(early))
pauses = [(int(e[1]), int(e[3])) for e in ev if e[2] == "PAUSE"]
def near(t0, v):
    return any(t0 <= t <= t0 + 20 and p == v for t, p in pauses)
need(near(1000, 1), "the guest's PAUSE did not pause")
need(near(1200, 0), "the guest's second PAUSE did not resume")
need(near(1700, 1), "the host's PAUSE did not pause")
need(near(1900, 0), "the host's second PAUSE did not resume")
need(not any(1300 < t < 1690 for t, p in pauses), "something paused between 1300 and 1690")
titles = [int(e[1]) for e in ev if e[2] == "TITLE"]
need(not any(1400 <= t < 2100 for t in titles), "the guest's * quit to the title")
need(any(2100 <= t <= 2130 for t in titles), "the host's * did not quit to the title")
end = [e for e in ev if e[2] == "END"]
need(end and end[0][4] == "1", "not two players at the end")
for f in fails:
    print("keys: FAIL -- " + f)
if fails:
    sys.exit(1)
print("keys: PASS")
PY
