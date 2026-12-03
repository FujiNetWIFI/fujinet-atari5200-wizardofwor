#!/usr/bin/env python3
"""checkrom.py IMG32 MAP LBL -- the cart rules, on the built image.

The 5200 cart edge has no R/W line: the cart serves every read in
$4000-$BFFF and sees no writes, so a store into the window is a read of
whatever byte is there -- a mailbox register. Over every code segment of
the netcode (a linear walk is exact: every table lives in RODATA):
  - no store and no read-modify-write with an absolute address in
    $4000-$BFFF;
  - the hotspot pages $B500-$B7FF are read only from MBOX, only with LDA
    abs or LDA abs,X/Y from a page-aligned base;
  - no JMP ($xxFF).
Over the game's code (tools/m6502dis.py on the patched 16K): no store or
read-modify-write into $4000-$BFFF at all, and nothing reads the arena or
the claim (the relocation's job; make reloc checks it on the original).
And on the image: the arena $B000-$B7FF is $FF; "FUJI" 1 1 0 at $BFE0 and
$02 at $BFE7; $BFFD is the original's ($FF: no BIOS title) and $BFFE points
into the netcode; CONSOL = $04 is the first thing NET_BOOT stores.
"""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import m6502dis as M

LEN = [1] * 256
for op, (mn, mode) in M.OPS.items():
    LEN[op] = M.LEN[mode]
STORES = {0x8D, 0x8E, 0x8C, 0x9D, 0x99}
RMW = {0x0E, 0x1E, 0x2E, 0x3E, 0x4E, 0x5E, 0x6E, 0x7E, 0xCE, 0xDE, 0xEE, 0xFE}
LDA_OK = {0xAD, 0xBD, 0xB9}     # lda abs, abs,X, abs,Y
CODE_SEGS = ("CODE", "PUMP", "MBOX", "SESCODE")


def main():
    img = open(sys.argv[1], 'rb').read()
    text = open(sys.argv[2]).read()
    lbl = {}
    for line in open(sys.argv[3]):
        m = re.match(r"al\s+([0-9A-Fa-f]+)\s+\.(\S+)", line)
        if m:
            lbl[m.group(2)] = int(m.group(1), 16)
    seglist = re.search(r"Segment list:\s*\n-+\s*\n(.*?)\n\n", text, re.S).group(1)
    segs = {}
    for line in seglist.splitlines():
        p = line.split()
        if len(p) >= 4 and re.fullmatch(r"[0-9A-Fa-f]{6}", p[1]):
            segs[p[0]] = (int(p[1], 16), int(p[2], 16))
    bad, walked = [], 0
    for name in CODE_SEGS:
        if name not in segs:
            continue
        s, e = segs[name]
        a = s
        while a <= e:
            op = img[a - 0x4000]
            n = LEN[op]
            arg = img[a - 0x4000 + 1] | (img[a - 0x4000 + 2] << 8) if n == 3 else None
            where = "%s $%04X" % (name, a)
            if op not in M.OPS:
                bad.append("%s: not an opcode ($%02X): data in a code segment?" % (where, op))
            if arg is not None and 0x4000 <= arg <= 0xBFFF:
                if op in STORES or op in RMW:
                    bad.append("%s: store/RMW to cart space $%04X" % (where, arg))
                if 0xB500 <= arg <= 0xB7FF:
                    if name != "MBOX":
                        bad.append("%s: hotspot $%04X read outside MBOX" % (where, arg))
                    elif op not in LDA_OK:
                        bad.append("%s: hotspot $%04X by opcode $%02X" % (where, arg, op))
                    elif op in (0xBD, 0xB9) and arg & 0xFF:
                        bad.append("%s: indexed hotspot base $%04X not page-aligned" % (where, arg))
            if op == 0x6C and arg is not None and arg & 0xFF == 0xFF:
                bad.append("%s: JMP ($%04X)" % (where, arg))
            a += n
        walked += e - s + 1
    # the game, as patched (the high half, with the moved blocks read from
    # their copies): no store into the cart window
    g16 = bytearray(img[0x4000:])
    for lo, hi in ((0xAFC6, 0xB894), (0xBFDB, 0xBFEA)):
        g16[lo - 0x8000:hi - 0x8000 + 1] = img[lo - 0x8000:hi - 0x8000 + 1]
    seeds = M.SEEDS
    try:
        code = M.trace(bytes(g16), seeds, fold=((0x6FC6, 0x7894), (0x7FDB, 0x7FEA)))
    except SystemExit as e:
        code = {}
        bad.append("the patched game does not trace: %s" % e)
    for a, (op, mn, mode, n, v) in code.items():
        if mode in ('abs', 'abx', 'aby') and v is not None and 0x4000 <= v <= 0xBFFF:
            if mn in M.WRITES and not (mn == 'jsr'):
                bad.append("game $%04X: %s $%04X into the cart window" % (a, mn, v))
            if 0xB000 <= v <= 0xB7FF or 0xBFE0 <= v <= 0xBFE7:
                bad.append("game $%04X: %s $%04X reads the arena or the claim" % (a, mn, v))
    if img[0x7000:0x7800] != b'\xFF' * 0x800:
        bad.append("the arena $B000-$B7FF is not all $FF")
    if img[0x7FE0:0x7FE8] != b'FUJI' + bytes([1, 1, 0, 2]):
        bad.append("no FUJI ROM-kind claim at $BFE0")
    if img[0x7FFD] != 0xFF:
        bad.append("$BFFD is not the original's $FF")
    boot = img[0x7FFE] | (img[0x7FFF] << 8)
    if boot != lbl.get("NET_BOOT"):
        bad.append("the start vector is $%04X, not NET_BOOT" % boot)
    else:
        b = img[boot - 0x4000:boot - 0x4000 + 32]
        if bytes([0xA9, 0x04, 0x8D, 0x1F, 0xC0]) not in b:
            bad.append("NET_BOOT does not store CONSOL = $04 first thing")
    if bad:
        for b in bad:
            print("checkrom: " + b)
        sys.exit("checkrom: FAIL ({} problems)".format(len(bad)))
    print("checkrom: OK -- {} bytes of netcode walked, {} game instructions, arena, claim, header"
          .format(walked, len(code)))


if __name__ == '__main__':
    main()
