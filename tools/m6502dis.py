#!/usr/bin/env python3
"""m6502dis.py -- a recursive-descent map of Wizard of Wor's code.

    m6502dis.py ROM16 [--list]      print the code ranges (or every instruction)

Used as a module by sitescan.py, relocmap.py and checkrom.py: trace(rom) gives
{address: (opcode, mnemonic, mode, length)} for every instruction reachable from
the reset vector, the RAM interrupt vectors the game installs and the handlers
it installs at run time (SEEDS). Anything not reached is data.

The ROM is 16K at $8000-$BFFF (one chip; the same bytes answer at $4000-$7FFF).
"""
import sys

BASE = 0x8000

# mode: imp acc imm zp zpx zpy abs abx aby ind izx izy rel
OPS = {}


def _op(code, mn, mode):
    OPS[code] = (mn, mode)


for mn, modes in {
    'adc': {0x69: 'imm', 0x65: 'zp', 0x75: 'zpx', 0x6D: 'abs', 0x7D: 'abx', 0x79: 'aby', 0x61: 'izx', 0x71: 'izy'},
    'and': {0x29: 'imm', 0x25: 'zp', 0x35: 'zpx', 0x2D: 'abs', 0x3D: 'abx', 0x39: 'aby', 0x21: 'izx', 0x31: 'izy'},
    'asl': {0x0A: 'acc', 0x06: 'zp', 0x16: 'zpx', 0x0E: 'abs', 0x1E: 'abx'},
    'bit': {0x24: 'zp', 0x2C: 'abs'},
    'cmp': {0xC9: 'imm', 0xC5: 'zp', 0xD5: 'zpx', 0xCD: 'abs', 0xDD: 'abx', 0xD9: 'aby', 0xC1: 'izx', 0xD1: 'izy'},
    'cpx': {0xE0: 'imm', 0xE4: 'zp', 0xEC: 'abs'},
    'cpy': {0xC0: 'imm', 0xC4: 'zp', 0xCC: 'abs'},
    'dec': {0xC6: 'zp', 0xD6: 'zpx', 0xCE: 'abs', 0xDE: 'abx'},
    'eor': {0x49: 'imm', 0x45: 'zp', 0x55: 'zpx', 0x4D: 'abs', 0x5D: 'abx', 0x59: 'aby', 0x41: 'izx', 0x51: 'izy'},
    'inc': {0xE6: 'zp', 0xF6: 'zpx', 0xEE: 'abs', 0xFE: 'abx'},
    'jmp': {0x4C: 'abs', 0x6C: 'ind'},
    'jsr': {0x20: 'abs'},
    'lda': {0xA9: 'imm', 0xA5: 'zp', 0xB5: 'zpx', 0xAD: 'abs', 0xBD: 'abx', 0xB9: 'aby', 0xA1: 'izx', 0xB1: 'izy'},
    'ldx': {0xA2: 'imm', 0xA6: 'zp', 0xB6: 'zpy', 0xAE: 'abs', 0xBE: 'aby'},
    'ldy': {0xA0: 'imm', 0xA4: 'zp', 0xB4: 'zpx', 0xAC: 'abs', 0xBC: 'abx'},
    'lsr': {0x4A: 'acc', 0x46: 'zp', 0x56: 'zpx', 0x4E: 'abs', 0x5E: 'abx'},
    'ora': {0x09: 'imm', 0x05: 'zp', 0x15: 'zpx', 0x0D: 'abs', 0x1D: 'abx', 0x19: 'aby', 0x01: 'izx', 0x11: 'izy'},
    'rol': {0x2A: 'acc', 0x26: 'zp', 0x36: 'zpx', 0x2E: 'abs', 0x3E: 'abx'},
    'ror': {0x6A: 'acc', 0x66: 'zp', 0x76: 'zpx', 0x6E: 'abs', 0x7E: 'abx'},
    'sbc': {0xE9: 'imm', 0xE5: 'zp', 0xF5: 'zpx', 0xED: 'abs', 0xFD: 'abx', 0xF9: 'aby', 0xE1: 'izx', 0xF1: 'izy'},
    'sta': {0x85: 'zp', 0x95: 'zpx', 0x8D: 'abs', 0x9D: 'abx', 0x99: 'aby', 0x81: 'izx', 0x91: 'izy'},
    'stx': {0x86: 'zp', 0x96: 'zpy', 0x8E: 'abs'},
    'sty': {0x84: 'zp', 0x94: 'zpx', 0x8C: 'abs'},
}.items():
    for c, m in modes.items():
        _op(c, mn, m)
for mn, c in {'bpl': 0x10, 'bmi': 0x30, 'bvc': 0x50, 'bvs': 0x70, 'bcc': 0x90, 'bcs': 0xB0,
              'bne': 0xD0, 'beq': 0xF0}.items():
    _op(c, mn, 'rel')
for mn, c in {'brk': 0x00, 'clc': 0x18, 'cld': 0xD8, 'cli': 0x58, 'clv': 0xB8, 'dex': 0xCA,
              'dey': 0x88, 'inx': 0xE8, 'iny': 0xC8, 'nop': 0xEA, 'pha': 0x48, 'php': 0x08,
              'pla': 0x68, 'plp': 0x28, 'rti': 0x40, 'rts': 0x60, 'sec': 0x38, 'sed': 0xF8,
              'sei': 0x78, 'tax': 0xAA, 'tay': 0xA8, 'tsx': 0xBA, 'txa': 0x8A, 'txs': 0x9A,
              'tya': 0x98}.items():
    _op(c, mn, 'imp')

LEN = {'imp': 1, 'acc': 1, 'imm': 2, 'zp': 2, 'zpx': 2, 'zpy': 2, 'rel': 2, 'izx': 2, 'izy': 2,
       'abs': 3, 'abx': 3, 'aby': 3, 'ind': 3}
WRITES = {'sta', 'stx', 'sty', 'inc', 'dec', 'asl', 'lsr', 'rol', 'ror'}
RMW = {'inc', 'dec', 'asl', 'lsr', 'rol', 'ror'}

# Entry points beyond the reset vector: the RAM vector table at $82E6 (copied
# to $0200-$020B; its $82xx targets), the per-mode VBI handlers installed in
# $0020 through $82B1, and the two DLI handlers stored into $0206.
SEEDS = [0x82F2, 0x82C2, 0x82CD, 0x85A4, 0x850E, 0x8EA8, 0x84C3, 0x9BD3]
# data inside the traced span: never decode these as code
DATA = [(0x82E6, 0x82F1)]


def rd(rom, a):
    return rom[(a - BASE) & 0x3FFF]


def inrom(a):
    return 0x4000 <= a <= 0xBFFF


def decode(rom, a):
    op = rd(rom, a)
    if op not in OPS:
        return None
    mn, mode = OPS[op]
    n = LEN[mode]
    v = None
    if n == 2:
        v = rd(rom, a + 1)
    elif n == 3:
        v = rd(rom, a + 1) | (rd(rom, a + 2) << 8)
    return (op, mn, mode, n, v)


COMPL = {'bpl': 'bmi', 'bmi': 'bpl', 'bne': 'beq', 'beq': 'bne', 'bcc': 'bcs', 'bcs': 'bcc',
         'bvc': 'bvs', 'bvs': 'bvc'}


def trace(rom, seeds=SEEDS, fold=()):
    """fold: (lo, hi) ranges of $4000-$7FFF to read as their $8000 mirror
    (the relocated game's moved blocks); other targets below $8000 are not
    followed (the netcode)."""
    def f(t):
        for lo, hi in fold:
            if lo <= t <= hi:
                return t + 0x4000
        return t
    code = {}
    work = [f(x) for x in seeds]
    owner = {}
    while work:
        a = work.pop()
        prev = None
        while True:
            if a in code or not (BASE <= a <= 0xBFFF):
                break
            if any(lo <= a <= hi for lo, hi in DATA):
                break
            d = decode(rom, a)
            if d is None:
                raise SystemExit("m6502dis: undecodable opcode $%02X at $%04X" % (rd(rom, a), a))
            op, mn, mode, n, v = d
            for k in range(n):
                if a + k in owner and owner[a + k] != a:
                    raise SystemExit("m6502dis: overlapping instructions at $%04X/$%04X" % (owner[a + k], a))
                owner[a + k] = a
            code[a] = d
            if mode == 'rel':
                t = (a + 2 + (v - 256 if v >= 128 else v)) & 0xFFFF
                work.append(t)
            if mn == 'jsr':
                if BASE <= f(v) <= 0xBFFF:
                    work.append(f(v))
            if mn == 'jmp' and mode == 'abs':
                if BASE <= f(v) <= 0xBFFF:
                    work.append(f(v))
                break
            if mn in ('rts', 'rti', 'brk') or (mn == 'jmp'):
                break
            # bmi x / bpl y: the pair always branches
            if mode == 'rel' and prev is not None and COMPL.get(mn) == prev:
                break
            prev = mn if mode == 'rel' else None
            a += n
    return code


def ranges(code):
    out, lo, end = [], None, None
    for a in sorted(code):
        n = code[a][3]
        if lo is None:
            lo, end = a, a + n
        elif a == end:
            end = a + n
        else:
            out.append((lo, end - 1))
            lo, end = a, a + n
    if lo is not None:
        out.append((lo, end - 1))
    return out


def fmt(a, d):
    op, mn, mode, n, v = d
    o = {'imp': '', 'acc': 'a', 'imm': '#$%02X', 'zp': '$%02X', 'zpx': '$%02X,x', 'zpy': '$%02X,y',
         'rel': '$%04X', 'izx': '($%02X,x)', 'izy': '($%02X),y', 'abs': '$%04X', 'abx': '$%04X,x',
         'aby': '$%04X,y', 'ind': '($%04X)'}[mode]
    if mode == 'rel':
        v = (a + 2 + (v - 256 if v >= 128 else v)) & 0xFFFF
    return ("%s %s" % (mn, o % v if '%' in o else o)).strip()


if __name__ == '__main__':
    rom = open(sys.argv[1], 'rb').read()
    code = trace(rom)
    if '--list' in sys.argv:
        for a in sorted(code):
            print("%04X  %s" % (a, fmt(a, code[a])))
    else:
        for lo, hi in ranges(code):
            print("$%04X-$%04X" % (lo, hi))
        print("%d instructions" % len(code))
