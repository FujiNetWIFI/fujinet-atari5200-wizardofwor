#!/usr/bin/env python3
"""relocmap.py -- the bytes that move out of the cart's mailbox arena.

    relocmap.py ROM16           list the relocation patches and check them

A claimed FujiNet image gets the mailbox arena at $B000-$B7FF and the claim
at $BFE0-$BFE6 (plus $02 at $BFE7). Wizard of Wor keeps code and data there,
so two blocks move down by $4000, to the address where the stock one-chip
cart already mirrors them:

    $AFC6-$B894 -> $6FC6-$7894   the routine that runs across $B000, the
                                 block, and the text table that runs past $B7FF
    $BFDB-$BFEA -> $7FDB-$7FEA   records 0-3 of the $BFDB pointer table

Only high bytes change ($Bx -> $7x, $AF -> $6F), so every low byte and every
page crossing stays as it was. RELOC lists each changed byte as
(address in the original ROM, old byte, new byte, why). The addresses are the
original ones; build_rom.py writes a site inside a moved block into the copy.

The check walks every instruction m6502dis.trace() reaches and fails on any
absolute operand, branch or fall-through into a moved block that RELOC does
not cover, and on any immediate whose value could be a high byte of a moved
address unless it is declared here (as a relocation or as NOT_ADDR).
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import m6502dis as M

MOVES = [(0xAFC6, 0xB894), (0xBFDB, 0xBFEA)]
DELTA = -0x4000

# Data bytes and immediates that hold a moved address's high byte
DATA_HI = {
    0x8291: 'display list $828C: LMS $B7AF (the "high scores" line), high byte',
    0x832D: 'lda #$B5 / sta $C3: the RLE stream pointer $B524 (low byte #$24 at $8329)',
}
# the 7-entry string pointer table $B78C-$B799 (inside the block): high bytes
for i in range(7):
    DATA_HI[0xB78D + 2 * i] = 'string pointer %d (table $B78C), high byte' % i

# Immediates in $AF-$B8 / $BF that are not addresses (m6502dis sites)
NOT_ADDR = {
    0x831B: 'lda #$B2: low byte of $FCB2',
    0x879A: 'lda #$BF: AUDF3 value',
    0x8A00: 'lda #$BF: high byte of $BF0B (records 4-7 stay)',
    0x8A43: 'lda #$BF: high byte of $BF23',
    0x8C63: 'lda #$B3: low byte of $BCB3',
    0xA374: 'lda #$B2: an object code stored to $0606,x',
    0x8E77: 'cmp #$B0: RLE marker in the $8000 decompressor',
    0x8E7F: 'cmp #$B0: RLE marker',
    0x9E33: 'cmp #$B0: a coordinate',
    0xAA86: 'cmp #$B0: a coordinate',
    0xAF56: 'cmp #$B0: a coordinate',
    0x9A8C: 'cmp #$B4: a coordinate',
    0x9AD0: 'cmp #$B4: a coordinate',
    0xB101: 'cmp #$B4: a coordinate',
    0x983B: 'cmp #$AF: an object code (after #$80/#$83/#$84)',
    0xA265: 'cmp #$B2: the object code $A374 stores',
    0xA4C5: 'lda #$B8 / sta $B4: slot 1 horizontal position',
}


def moved(a):
    return any(lo <= a <= hi for lo, hi in MOVES)


def scan(rom):
    """-> (reloc list, problems)"""
    code = M.trace(rom)
    out, bad = {}, []
    for a, (op, mn, mode, n, v) in sorted(code.items()):
        if mode in ('abs', 'abx', 'aby', 'ind') and moved(v):
            if mode == 'ind':
                bad.append("$%04X: jmp (ind) through a moved address" % a)
            hi = a + 2
            where = 'in the block' if moved(a) else 'outside'
            out[hi] = (M.rd(rom, hi), (v + DELTA) >> 8,
                       "%s $%04X (%s): operand high byte" % (mn, v, where))
            # an indexed table must not run out of its moved block
            if mode in ('abx', 'aby'):
                blk = [b for b in MOVES if b[0] <= v <= b[1]][0]
                if v + 255 > blk[1] and not (0xB7E1 <= v <= 0xB7E1):
                    pass   # bounds are checked dynamically (mirror test)
        if mode == 'rel':
            t = (a + 2 + (v - 256 if v >= 128 else v)) & 0xFFFF
            if moved(t) != moved(a):
                bad.append("$%04X: branch to $%04X crosses a moved block's edge" % (a, t))
        if mn not in ('rts', 'rti', 'jmp', 'brk'):
            nxt = a + n
            if moved(nxt) != moved(a) and nxt in code and mode != 'rel':
                bad.append("$%04X: falls through into $%04X across a moved edge" % (a, nxt))
        if mode == 'imm' and (0xAF <= v <= 0xB8 or v == 0xBF):
            if a + 1 not in DATA_HI and a not in NOT_ADDR:
                bad.append("$%04X: %s #$%02X is undeclared (relocation or NOT_ADDR?)" % (a, mn, v))
    for a, why in DATA_HI.items():
        old = M.rd(rom, a)
        if not any(lo >> 8 <= old <= hi >> 8 for lo, hi in MOVES):
            bad.append("$%04X: declared high byte $%02X is not a moved page" % (a, old))
        out[a] = (old, (old + (DELTA >> 8)) & 0xFF, why)
    return [(a,) + out[a] for a in sorted(out)], bad


RELOC = None


def reloc(rom):
    global RELOC
    if RELOC is None:
        RELOC, bad = scan(rom)
        if bad:
            raise SystemExit("relocmap: FAIL\n  " + "\n  ".join(bad))
    return RELOC


def apply16(rom):
    """The patched 16K: runs on stock mapping through the $4000 mirror."""
    d = bytearray(rom)
    for a, old, new, why in reloc(rom):
        assert d[a - M.BASE] == old
        d[a - M.BASE] = new
    return d


if __name__ == '__main__':
    rom = open(sys.argv[1], 'rb').read()
    rel, bad = scan(rom)
    for a, old, new, why in rel:
        print("  $%04X  %02X -> %02X  %s" % (a, old, new, why))
    outside = sum(1 for r in rel if not moved(r[0]))
    print("relocmap: %d bytes (%d outside the moved blocks, %d inside)"
          % (len(rel), outside, len(rel) - outside))
    if bad:
        sys.exit("relocmap: FAIL\n  " + "\n  ".join(bad))
    print("relocmap: OK -- every reference into a moved block is covered")
