"""patches.py -- every byte of Wizard of Wor the netplay image changes,
besides the relocation (tools/relocmap.py).

(address, original bytes, new bytes, why). Addresses are the original ROM's
($8000-$BFFF); a site inside a moved block ($AFC6-$B894, $BFDB-$BFEA) is
written into its copy at $-4000 (tools/build_rom.py). New bytes are hex
bytes or symbols from the netcode's label file: NAME (two bytes, lo hi),
<NAME, >NAME, NAME+n. tools/build_rom.py refuses a site whose original bytes
do not match; tools/check_patch.py fails on any change not declared here.
"""

# ---- RTCLOK: the sim's clock (hooks.s) for every read of $01/$02 and the
# one store; the waits that only spun on it are PARK sites below
RTCLOK = [
    (0x82DA, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x8519, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x8540, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x88D9, 'A6 01', 'A6 <SYN_CLKHI', 'ldx $01'),
    (0x88E4, 'E4 01', 'E4 <SYN_CLKHI', 'cpx $01'),
    (0x8960, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x8F24, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x907A, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x90D5, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x9121, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x968C, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x96B0, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x9C57, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x9CB2, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0x9CBA, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA0B5, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA0BD, 'E4 02', 'E4 <SYN_CLKLO', 'cpx $02'),
    (0xA10A, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA10E, 'A5 01', 'A5 <SYN_CLKHI', 'lda $01'),
    (0xA4F9, 'A4 02', 'A4 <SYN_CLKLO', 'ldy $02'),
    (0xA512, 'C4 02', 'C4 <SYN_CLKLO', 'cpy $02'),
    (0xA760, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA7F0, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA8F3, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA989, 'A6 02', 'A6 <SYN_CLKLO', 'ldx $02'),
    (0xA98C, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA9A0, 'E4 02', 'E4 <SYN_CLKLO', 'cpx $02'),
    (0xA9F0, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xA9F5, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xAA0C, 'E4 02', 'E4 <SYN_CLKLO', 'cpx $02'),
    (0xAA1E, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xAA29, 'E4 02', 'E4 <SYN_CLKLO', 'cpx $02'),
    (0xAAF0, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xAB4C, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xAB57, 'E4 02', 'E4 <SYN_CLKLO', 'cpx $02'),
    (0xAB61, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xAB6C, 'E4 02', 'E4 <SYN_CLKLO', 'cpx $02'),
    (0xB127, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xB38F, 'A5 02', 'A5 <SYN_CLKLO', 'lda $02'),
    (0xAA5C, '85 02', '85 <SYN_CLKLO', 'sta $02'),
]

# ---- the collision registers as the frame after a tick left them
# (hooks.s COLL_CAPTURE); DLI#1's own reads stay live (NET_D1)
COLL = [
    (0x8F11, 'AD 00 C0', 'AD SYN_COLL+0', 'lda $C000'),
    (0x8F17, 'AD 01 C0', 'AD SYN_COLL+1', 'lda $C001'),
    (0x8F34, 'AD 00 C0', 'AD SYN_COLL+0', 'lda $C000'),
    (0x8F46, 'AD 01 C0', 'AD SYN_COLL+1', 'lda $C001'),
    (0x8FA7, 'AD 00 C0', 'AD SYN_COLL+0', 'lda $C000'),
    (0x8FB9, 'AD 01 C0', 'AD SYN_COLL+1', 'lda $C001'),
    (0x93DA, 'AD 02 C0', 'AD SYN_COLL+2', 'lda $C002'),
    (0x93E3, 'AD 0A C0', 'AD SYN_COLL+10', 'lda $C00A'),
    (0x93F7, 'AD 0A C0', 'AD SYN_COLL+10', 'lda $C00A'),
    (0x943B, 'AD 03 C0', 'AD SYN_COLL+3', 'lda $C003'),
    (0x9444, 'AD 0B C0', 'AD SYN_COLL+11', 'lda $C00B'),
    (0x9458, 'AD 0B C0', 'AD SYN_COLL+11', 'lda $C00B'),
    (0x9A79, 'BD 00 C0', 'BD SYN_COLL+0', 'lda $C000,x'),
    (0x9ABD, 'BD 00 C0', 'BD SYN_COLL+0', 'lda $C000,x'),
    (0xA926, 'AD 04 C0', 'AD SYN_COLL+4', 'lda $C004'),
    (0xA92D, 'AD 0A C0', 'AD SYN_COLL+10', 'lda $C00A'),
    (0xA930, '0D 0B C0', '0D SYN_COLL+11', 'ora $C00B'),
    (0xA940, 'AD 05 C0', 'AD SYN_COLL+5', 'lda $C005'),
    (0xA947, 'AD 0A C0', 'AD SYN_COLL+10', 'lda $C00A'),
    (0xA94A, '0D 0B C0', '0D SYN_COLL+11', 'ora $C00B'),
    (0xAAA6, 'AD 04 C0', 'AD SYN_COLL+4', 'lda $C004'),
    (0xAAB6, 'AD 05 C0', 'AD SYN_COLL+5', 'lda $C005'),
    (0xB025, 'BD 00 C0', 'BD SYN_COLL+0', 'lda $C000,x'),
]

PARK87 = [0x8615, 0x8623, 0xA0BA, 0xA0C9, 0xA3E6, 0xA3F7, 0xA50C, 0xA518,
          0xA7E6, 0xA8A3, 0xA99A, 0xA9D5, 0xAA06, 0xAA23, 0xAAC5, 0xAAEA,
          0xAB41, 0xAB51, 0xAB66]

PARK = [
    # ---- the main thread's waits: one NET_PARK a pass (hooks.s)
    (0x83C3, 'A5 02 C5 02 F0 FC', '20 P_FRAME EA EA EA', 'boot: one frame'),
    (0x8458, 'A5 02 C5 02 F0 FC', '20 P_FRAME EA EA EA', 'title: one frame a pass'),
    (0x85AF, 'A6 02 E4 02 F0 FC', '20 P_FRAME EA EA EA', 'game start: one frame'),
    (0x8813, 'A5 02 C5 02 F0 FC', '20 P_FRAME EA EA EA', 'quit to title: one frame'),
    (0xA41D, 'A5 02 C5 02 F0 FC', '20 P_FRAME EA EA EA', 'dungeon end: one frame'),
    (0xA093, 'A5 02 C5 7D', '20 P_A093 EA', 'the main loop: one pass a frame'),
    (0x847E, 'A6 26 D0 FC A2 FF', '20 P_W26 EA EA EA', 'title: the key debounce'),
    (0xA394, 'BD 06 06 C9 FF D0 F9', '20 P_A394 EA EA EA EA', 'a monster slot to free'),
    (0xA88D, 'AD B5 06 D0 FB', '20 P_A88D EA EA', 'the Wizard comes: $06B5 to clear'),
    (0xA918, 'AD 06 06 C9 FF', '20 P_A918 EA EA', 'the Wizard dies: his slot to free'),
    (0xA8C5, 'A5 BD C9 05', '20 P_A8C5 EA', "the Wizard's loop"),
    (0xAA67, 'A5 02 CD 7C 06', '20 P_AA67 EA EA', "the Worluk's loop"),
    (0x88E1, '20 60 89', '20 P_8960', 'high scores: a pass a frame'),
] + [(a, '20 D4 87', '20 P_87D4', 'a loop of the keypad check: a pass a frame')
     for a in PARK87]

PATCHES = RTCLOK + COLL + PARK + [
    # ---- the boot: the session first, the engine armed after the RAM clear
    (0x8323, '20 54 8C', '20 NET_POST', 'after the RAM clear and vectors: arm'),
    (0x82EA, 'CD 82', 'NET_DVBI', 'VVBLKD: the tick'),
    (0x82F0, 'C2 82', 'NET_KEY', 'VKYBDF: keys into the record'),
    (0xBFFE, 'F2 82', 'NET_BOOT', 'the cart\'s start vector: the session'),
    # ---- the VBI: no keypad interrupt inside the sim; the keypad scan
    (0x82CE, '58', 'EA', 'root VBI cli -> nop'),
    (0x82E0, '8D 1F C0', '20 NET_CONSOL', 'sta CONSOL: controller 1 in a match'),
    # ---- dropped frames take the play VBI's display tail (NETP = 1)
    (0x8EB8, '84', '<NETP', 'lda $84: paused, or a dropped frame'),
    (0x9372, '84', '<NETP', 'lda $84: the tail ends here then'),
    # ---- DLI#3's sim part: only after a tick, with main parked
    (0x9C84, 'A2 50 A0 05', '4C NET_D3 EA', 'ldx #$50 / ldy #5 -> jmp NET_D3'),
    # ---- DLI#1's player-shoots-player snapshot, kept aside
    (0x9C11, 'AD 08 C0 85 A8 AD 09 C0 85 A9', '20 NET_D1 EA EA EA EA EA EA EA',
     'M0PL/M1PL -> HOLD_A8/A9'),
    # ---- the main thread's HITCLRs also clear the copy the game reads
    (0x948A, '8D 1E C0', '20 NET_HITCLR_V', "the play VBI's HITCLR: its view starts over"),
    (0x8695, '8D 1E C0', '20 NET_HITCLR', 'dungeon setup'),
    (0xA545, '8D 1E C0', '20 NET_HITCLR', 'dungeon end'),
    (0xA8E8, '8D 1E C0', '20 NET_HITCLR', 'the Wizard comes'),
    (0xAA50, '8D 1E C0', '20 NET_HITCLR', 'the Worluk comes'),
    # ---- inputs: the stick routine's pots, the fire buttons
    (0xAFD0, 'B5 11', 'B5 <SYN_POT', 'lda $11,x (moved: $6FD0)'),
    (0xAFF2, 'B5 11', 'B5 <SYN_POT', 'lda $11,x (moved: $6FF2)'),
    (0xB02C, 'BD 10 C0', 'BD SYN_TRIG', 'lda TRIG0,x: release latch (moved)'),
    (0x92CC, 'AD 10 C0', 'AD SYN_TRIG', 'lda TRIG0: fire'),
    (0x92F5, 'AD 11 C0', 'AD SYN_TRIG+1', 'lda TRIG1: fire'),
    (0x846D, 'AD 10 C0', 'AD SYN_TTRIG', 'title: lda TRIG0'),
    (0x8472, 'AD 11 C0', 'AD SYN_TTRIG+1', 'title: lda TRIG1'),
    (0x8986, 'AD 10 C0', 'AD SYN_TTRIG', 'high scores: lda TRIG0'),
    (0x898B, 'AD 11 C0', 'AD SYN_TTRIG+1', 'high scores: lda TRIG1'),
    # ---- POKEY RANDOM: the sim's generator
    (0x9A25, 'AD 0A E8', '20 RND_LDA', 'monster AI: chase or wander (DLI#3)'),
    (0x9A48, '2D 0A E8', '20 RND_AND', 'monster AI: a random direction mask'),
    (0x9A4E, 'AC 0A E8', '20 RND_LDY', 'monster AI: lowest or highest bit'),
    (0xA5AB, 'AD 0A E8', '20 RND_LDA', 'the next dungeon'),
    (0xA630, 'AD 0A E8', '20 RND_LDA', 'a spawn cell'),
    (0xAAD2, 'AD 0A E8', '20 RND_LDA', 'the Worluk killed: the Wizard?'),
    (0xAB47, 'AD 0A E8', '20 RND_LDA', 'the Worluk escaped: the Wizard?'),
    (0xABBF, 'AD 0A E8', '20 RND_LDA', "the Wizard's cell"),
    (0xABC2, '6D 0A E8', '20 RND_ADC', "the Wizard's cell"),
    # ---- a leftover INC into ROM: reads only now (no write cycles on the
    # cart's bus; its flags are dead: JMP, then LDA)
    (0x937C, 'EE 80 93', '2C 80 93', 'inc $9380 -> bit $9380'),
]
