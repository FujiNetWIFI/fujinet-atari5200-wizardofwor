#!/usr/bin/env bash
# run_det.sh -- the determinism gate. Build A (fuzzed inputs, SOLO lockstep,
# monsters dying on schedule so dungeons end) against build B (the same,
# plus 9 dropped frames every 64 ticks and a random delay of up to most of
# a frame after every tick's VBI, which moves main, the network's time and
# the dropped frames around the sim): every tick's whole-state checksum must
# match over DET_TICKS ticks, and the run must have gone somewhere: two or
# more dungeons, the Worluk, a game over.
#   DET_B=<variant> DET_EXPECT=fail   a det-neg build: must diverge
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE"
TICKS="${DET_TICKS:-12000}"
B="${DET_B:-detB}"
EXPECT="${DET_EXPECT:-pass}"
SECS=$(( TICKS / 12 + 300 ))
for v in detA $B; do
    rm -rf "build/snap/$v"
    DET_TICKS=$TICKS SECS=$SECS SNAPDIR="build/snap/$v" \
        emu/run.sh "build/wow_$v.a52" det > "build/$v.out" 2> "build/$v.err" || true
done
python3 - "$TICKS" "$B" "$EXPECT" <<'PY'
import sys
want = int(sys.argv[1])
def load(p):
    t, end = {}, []
    for line in open(p):
        if line.startswith("T "):
            _, tick, crc = line.split()
            t[int(tick)] = crc
        elif line.startswith("END"):
            end.append(line.strip())
    return t, end
a, ea = load("build/detA.out")
b, eb = load("build/%s.out" % sys.argv[2])
common = sorted(set(a) & set(b))
bad = [k for k in common if a[k] != b[k]]
print("det: A %d ticks, B %d ticks, %d compared" % (len(a), len(b), len(common)))
for line in ea:
    print("det: A " + line)
for line in eb:
    print("det: B " + line)
ok = True
if len(common) < want:
    print("det: FAIL -- only %d ticks compared (want %d)" % (len(common), want)); ok = False
if bad:
    print("det: FAIL -- %d ticks differ, first at tick %d (A %s, B %s)" % (len(bad), bad[0], a[bad[0]], b[bad[0]]))
    ok = False
for name, e in (("A", ea), ("B", eb)):
    if e:
        f = e[0].split()
        st = f[f.index("stat") + 1:]
        # +27.. PARKED PUMP_ST TICKED D3_PEND FR_SIM V_END MAIN_LATE DROP_PARK D3_VBI SIM_LATE
        late, slate = int(st[6], 16), int(st[9], 16)
        if late or slate:
            print("det: FAIL -- %s: main resumed late %d times, the VBI's sim started late %d"
                  % (name, late, slate))
            ok = False
if ea:
    f = ea[0].split()
    lvl = int(f[f.index("level") + 1]); ba = f[f.index("BA") + 1].split(","); overs = int(f[f.index("overs") + 1])
    if lvl < 2 or "01" not in ba or overs < 1:
        print("det: FAIL -- the run did not go far enough (level %d, BA %s, overs %d)" % (lvl, ba, overs))
        ok = False
if sys.argv[3] == "fail":
    if bad and len(common) >= 200:
        print("det-neg: PASS -- the sims diverge at tick %d, as they must" % bad[0])
        sys.exit(0)
    print("det-neg: FAIL -- the gate cannot see the bug it exists to catch")
    sys.exit(1)
if ok:
    print("det: PASS -- %d ticks, every whole-state checksum equal" % len(common))
sys.exit(0 if ok else 1)
PY
