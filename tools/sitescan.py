#!/usr/bin/env python3
"""sitescan.py -- every instruction the netcode must intercept, found
statically on the traced code (m6502dis.trace).

    sitescan.py ROM16 [--loops]

Sections: RTCLOK ($01/$02), collisions ($C000-$C00F reads), HITCLR
($C01E), RANDOM ($E80A), triggers ($C010-$C013), pots ($11-$18), CONSOL
($C01F writes), the key cell ($19), and with --loops every backward branch
or jump (a loop) with the cells its body reads that interrupts write
(SYNC), and the subroutines it calls.

tools/patches.py is checked against this list by check_sites() (hook gate):
every site must be patched or declared as left alone (sites.KEEP).
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import m6502dis as M

# cells the interrupts write and main-thread loops wait on (profile: W map)
SYNC = {0x01: 'RTCLOK hi', 0x02: 'RTCLOK lo', 0x19: 'key', 0x26: 'key debounce',
        0xE4: 'jingle step', 0xE3: 'jingle count', 0x067C: 'draw latch', 0x84: 'pause',
        0x06D9: 'attract timer', 0x85: 'death timer 0', 0x86: 'death timer 1'}


def operand_addr(d):
    op, mn, mode, n, v = d
    if mode in ('zp', 'zpx', 'zpy', 'abs', 'abx', 'aby'):
        return v
    return None


def categories(code):
    cat = {k: [] for k in ('rtclk', 'rtclk_w', 'coll', 'hitclr', 'random', 'trig', 'pot', 'consol',
                          'key_r', 'key_w')}
    for a, d in sorted(code.items()):
        op, mn, mode, n, v = d
        t = operand_addr(d)
        if t is None:
            continue
        w = mn in M.WRITES
        if t in (0x01, 0x02):
            cat['rtclk_w' if w else 'rtclk'].append(a)
        if 0xC000 <= t <= 0xC00F and not w:
            cat['coll'].append(a)
        if t == 0xC01E and w:
            cat['hitclr'].append(a)
        if t == 0xE80A:
            cat['random'].append(a)
        if 0xC010 <= t <= 0xC013 and not w:
            cat['trig'].append(a)
        if 0x11 <= t <= 0x18 and not w:
            cat['pot'].append(a)
        if t == 0xC01F and w:
            cat['consol'].append(a)
        if t == 0x19:
            cat['key_w' if w else 'key_r'].append(a)
    return cat


def loops(code):
    out = []
    for a, d in sorted(code.items()):
        op, mn, mode, n, v = d
        if mode == 'rel':
            t = (a + 2 + (v - 256 if v >= 128 else v)) & 0xFFFF
        elif mn == 'jmp' and mode == 'abs':
            t = v
        else:
            continue
        if t > a or a - t > 0x60:
            continue
        reads, calls = set(), set()
        for b in sorted(code):
            if t <= b <= a:
                e = code[b]
                x = operand_addr(e)
                if e[1] == 'jsr':
                    calls.add(e[4])
                elif x is not None and x in SYNC and e[1] not in M.WRITES:
                    reads.add(x)
        out.append((t, a, sorted(reads), sorted(calls)))
    return out


def main():
    rom = open(sys.argv[1], 'rb').read()
    code = M.trace(rom)
    for k, v in categories(code).items():
        print("%-8s %3d  %s" % (k, len(v), " ".join("%04X" % a for a in v)))
    if '--loops' in sys.argv:
        for t, a, reads, calls in loops(code):
            if reads or 0x87D4 in calls:
                print("LOOP %04X-%04X  sync %s  calls %s" % (
                    t, a, ",".join("$%02X" % r if r < 0x100 else "$%04X" % r for r in reads),
                    ",".join("$%04X" % c for c in calls)))


if __name__ == '__main__':
    main()
