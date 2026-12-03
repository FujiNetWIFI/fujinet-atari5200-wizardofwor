; main.s -- the netcode for Wizard of Wor (Atari 5200) on the FujiNet
; cartridge: one assembly unit, linked by src/wow.cfg into the low half of
; the 32K image (around the game's moved blocks) and RAM the game never
; touches. tools/build_rom.py splices it around the game and applies
; tools/relocmap.py and tools/patches.py.
;
; Build switches (-D):
;   BUILD_KIND  0 hook (local only, no network), 1 net, 2 solo
;   SOLO_DELAY  solo builds: the input delay d
;   FUZZ        inputs from in-console random streams (det, rig)
;   TRACE       every tick's whole-state checksum in STAT (det)
;   STALL_N     det B: N dropped frames every 64 ticks
;   JITTER      det B: a random delay after every tick's VBI
;   QUICKGAME   full-game rigs: monsters die on schedule (LS_QUICK)
;   AUTO_JOIN   rig: challenge the first waiting player
;   GUEST_SEED  rig: per-console GUESTnn digits

        .setcpu "6502"

.ifndef FUZZ
FUZZ = 0
.endif
.ifndef TRACE
TRACE = 0
.endif
.ifndef STALL_N
STALL_N = 0
.endif
.ifndef JITTER
JITTER = 0
.endif
.ifndef AUTO_JOIN
AUTO_JOIN = 0
.endif
.ifndef BUILD_KIND
BUILD_KIND = 1                  ; 0 hook (local only), 1 net, 2 solo
.endif
.ifndef SOLO_DELAY
SOLO_DELAY = 2
.endif

        .include "defs.inc"
        .include "vars.inc"

        .segment "CODE"
        .include "hooks.s"
        .include "netcode/lockstep.s"
        .include "netcode/image.inc"
        .include "netcode/resync.s"
        .include "netcode/pump.s"
        .include "netcode/mailbox.s"
        .include "netcode/session.s"
        .include "ui/text.s"

        .export NET_BOOT, NET_POST, NET_DVBI, NET_KEY, NET_CONSOL, NET_D3, NET_D1
        .export NET_HITCLR, NET_HITCLR_V, RND_LDA, RND_LDY, RND_AND, RND_ADC
        .export P_87D4, P_8960, P_FRAME, P_A093, P_AA67, P_A8C5, P_W26
        .export P_A394, P_A88D, P_A918
        .export SYN_CLKLO, SYN_CLKHI, SYN_POT, SYN_TRIG, SYN_TTRIG, SYN_COLL, NETP
        .export NET_PARK, NET_GATE, PUMP_STEP
