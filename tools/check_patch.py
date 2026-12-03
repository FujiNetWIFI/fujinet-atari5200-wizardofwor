#!/usr/bin/env python3
"""check_patch.py -- every change to the game is declared.

    check_patch.py ROM16 IMG32

The high half ($8000-$BFFF) may differ from the original only at the
relocation's bytes (tools/relocmap.py), at tools/patches.py sites, inside
the moved blocks (their old home: dead code and data now), in the mailbox
arena and at the claim. The low half must hold the moved blocks exactly as
the high half's (patched) copy of them.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import relocmap
from patches import PATCHES
from build_rom import ARENA, CLAIM


def main():
    orig = open(sys.argv[1], 'rb').read()
    img = open(sys.argv[2], 'rb').read()
    hi = img[0x4000:]
    ok = set()
    for a, old, new, why in relocmap.reloc(orig):
        ok.add(a)
    for addr, old, new, why in PATCHES:
        ok.update(range(addr, addr + len(old.split())))
    for lo, h in relocmap.MOVES + [ARENA]:
        ok.update(range(lo, h + 1))
    ok.update(range(CLAIM[0], CLAIM[0] + len(CLAIM[1])))
    bad = [a for a in range(0x8000, 0xC000) if hi[a - 0x8000] != orig[a - 0x8000] and a not in ok]
    if bad:
        sys.exit("check_patch: FAIL -- the game differs undeclared at " +
                 " ".join("$%04X" % a for a in bad[:16]))
    # the moved blocks' copies in the low half: the original bytes but at
    # the relocation's and the patches' sites
    sites = {a for a, old, new, why in relocmap.reloc(orig)}
    for addr, old, new, why in PATCHES:
        sites.update(range(addr, addr + len(old.split())))
    for lo, h in relocmap.MOVES:
        for a in range(lo, h + 1):
            low = img[a - 0x8000]          # $-4000 in the image: offset a-$8000
            if low != orig[a - 0x8000] and a not in sites:
                sys.exit("check_patch: FAIL -- the moved copy of $%04X ($%04X) differs undeclared"
                         % (a, a - 0x4000))
    nd = sum(1 for a in range(0x8000, 0xC000) if hi[a - 0x8000] != orig[a - 0x8000])
    print("check_patch: OK -- %d patch sites, %d relocated bytes; the game differs in %d bytes"
          % (len(PATCHES), len(relocmap.reloc(orig)), nd))


if __name__ == '__main__':
    main()
