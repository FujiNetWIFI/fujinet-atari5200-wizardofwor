#!/usr/bin/env python3
"""build_rom.py -- the 32K FujiNet image of Wizard of Wor.

    build_rom.py ROM16 NET.bin NET.lbl NET.map OUT.a52   the netplay image
    build_rom.py --org ROM16 OUT32       the relocated game alone, as a flat
                                         32K: $8000-$BFFF and its mirror at
                                         $4000, the arena $FF, unclaimed
    build_rom.py --mirror ROM16 OUT16    the relocated 16K (make mirror)

The game is a 16K one-chip cart at $8000-$BFFF, mirrored at $4000. The
image keeps it at $8000 and moves the two blocks the FujiNet cart needs
($B000-$B7FF: the mailbox arena; $BFE0-$BFE7: the claim) to their mirror
addresses in the low half (tools/relocmap.py):

    $4000-$6FC5  LO: netcode            $8000-$BFFF  the game, patched
    $6FC6-$7894  the moved block        $B000-$B7FF  $FF: the arena
    $7895-$7FDA  HI: netcode            $BFE0-$BFE7  the claim
    $7FDB-$7FEA  the moved records

The relocation and tools/patches.py are applied to the 16K first, at the
original addresses; the moved blocks are then copied down. NET.bin is
ld65's output (src/wow.cfg): LO then HI, each filled to its size.
"""
import hashlib, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import relocmap
from patches import PATCHES

SHA1 = '49debdf3c133fde9905d6d9137da5d8dff8d6283'
SIZE = 0x4000
WIN = 0x4000
AREAS = [('LO', 0x4000, 0x2FC6), ('HI', 0x7895, 0x0746)]
ARENA = (0xB000, 0xB7FF)
CLAIM = (0xBFE0, b'FUJI' + bytes([1, 1, 0, 2]))   # ROM kind (0 + 1); $BFE7 = $02


def off(a):
    return a - WIN


def load_orig(path):
    d = open(path, 'rb').read()
    if len(d) != SIZE or hashlib.sha1(d).hexdigest() != SHA1:
        sys.exit("build_rom: %s is not Wizard of Wor (sha1 %s)" % (path, SHA1))
    return d


def labels(path):
    syms = {}
    for line in open(path):
        m = re.match(r"al\s+([0-9A-Fa-f]+)\s+\.(\S+)", line)
        if m:
            syms[m.group(2)] = int(m.group(1), 16)
    return syms


def value(spec, syms):
    m = re.fullmatch(r"([<>]?)([A-Za-z_][A-Za-z0-9_]*)(?:\+(\d+))?", spec)
    if not m:
        sys.exit("build_rom: bad patch spec %r" % spec)
    if m.group(2) not in syms:
        sys.exit("build_rom: patch symbol %s not in the label file" % m.group(2))
    v = syms[m.group(2)] + int(m.group(3) or 0)
    if m.group(1) == '<':
        return [v & 0xFF]
    if m.group(1) == '>':
        return [v >> 8]
    return [v & 0xFF, v >> 8]


def new_bytes(spec, syms):
    out = []
    for tok in spec.split():
        if re.fullmatch(r"[0-9A-Fa-f]{2}", tok):
            out.append(int(tok, 16))
        else:
            out += value(tok, syms)
    return out


def patch16(orig, syms):
    """The relocated 16K with tools/patches.py applied (at $8000)."""
    g = bytearray(relocmap.apply16(orig))
    skip = {int(x, 16) for x in os.environ.get('PATCH_SKIP', '').split(',') if x}
    for addr, old, new, why in PATCHES:
        if addr in skip:
            continue
        ob = bytes(int(x, 16) for x in old.split())
        nb = new_bytes(new, syms)
        if len(ob) != len(nb):
            sys.exit("build_rom: patch $%04X changes size (%s)" % (addr, why))
        o = addr - 0x8000
        if bytes(g[o:o + len(ob)]) != ob:
            sys.exit("build_rom: patch $%04X: the ROM holds %s, not %s" %
                     (addr, g[o:o + len(ob)].hex(' '), old))
        g[o:o + len(ob)] = bytes(nb)
    return g


def lay32(g16, net=None):
    """32K: g16 in the high half; the moved blocks in the low half; the
    rest of the low half netcode (or $FF)."""
    img = bytearray(b'\xFF' * 0x8000)
    img[0x4000:0x8000] = g16
    for lo, hi in relocmap.MOVES:
        img[off(lo - 0x4000):off(hi - 0x4000) + 1] = g16[lo - 0x8000:hi - 0x8000 + 1]
    img[off(ARENA[0]):off(ARENA[1]) + 1] = b'\xFF' * (ARENA[1] - ARENA[0] + 1)
    if net is not None:
        want = sum(a[2] for a in AREAS)
        if len(net) != want:
            sys.exit("build_rom: netcode is %d bytes, expected %d" % (len(net), want))
        pos = 0
        for name, start, size in AREAS:
            img[off(start):off(start) + size] = net[pos:pos + size]
            pos += size
        img[off(CLAIM[0]):off(CLAIM[0]) + len(CLAIM[1])] = CLAIM[1]
    return img


def main():
    a = sys.argv[1:]
    if a and a[0] == '--mirror':
        open(a[2], 'wb').write(relocmap.apply16(load_orig(a[1])))
        return
    if a and a[0] == '--org':
        g16 = relocmap.apply16(load_orig(a[1]))
        open(a[2], 'wb').write(lay32(g16))
        return
    if len(a) != 5:
        sys.exit(__doc__)
    orig = load_orig(a[0])
    net = open(a[1], 'rb').read()
    syms = labels(a[2])
    g16 = patch16(orig, syms)
    open(a[4], 'wb').write(lay32(g16, net))


if __name__ == '__main__':
    main()
