#!/usr/bin/env python3
"""mirror_check.py -- compare the stock and the relocated 16K runs.

    mirror_check.py STOCK.ram RELOC.ram RELOC.log [EVERY]

The RAM images (16K each, every EVERY frames) must be equal except for
pointer cells that hold a moved address: there the relocated run holds the
stock value minus $40 in the high byte (POINTER_HI). The stack page is
compared the same way (return addresses into moved code). The relocated
run must report no read of the arena or the claim.
"""
import sys

MOVED_HI = set(range(0xAF, 0xB9)) | {0xBF}


def main():
    a = open(sys.argv[1], 'rb').read()
    b = open(sys.argv[2], 'rb').read()
    logtxt = open(sys.argv[3]).read()
    every = int(sys.argv[4]) if len(sys.argv) > 4 else 8
    if len(a) != len(b) or not a:
        sys.exit("mirror_check: FAIL -- dump sizes differ (%d, %d)" % (len(a), len(b)))
    n = len(a) // 0x4000
    translated, cells = 0, {}
    for i in range(n):
        x = a[i * 0x4000:(i + 1) * 0x4000]
        y = b[i * 0x4000:(i + 1) * 0x4000]
        if x == y:
            continue
        for k in range(0x4000):
            if x[k] != y[k]:
                if x[k] in MOVED_HI and y[k] == x[k] - 0x40:
                    translated += 1
                    cells[k] = cells.get(k, 0) + 1
                    continue
                sys.exit("mirror_check: FAIL -- frame %d, $%04X: stock $%02X, relocated $%02X"
                         % ((i + 1) * every, k, x[k], y[k]))
    print("mirror_check: %d RAM images equal (%d frames); %d pointer bytes translated in cells %s"
          % (n, n * every, translated, " ".join("$%04X" % c for c in sorted(cells))))
    reads = [l for l in logtxt.splitlines() if l.startswith('frames')]
    if not reads or not reads[-1].endswith(' 0'):
        sys.exit("mirror_check: FAIL -- arena/claim reads:\n" + logtxt)
    print("mirror_check: OK -- " + reads[-1])


if __name__ == '__main__':
    main()
