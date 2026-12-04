; hooks.s -- where the netcode meets Wizard of Wor.
;
; The game's sim runs in three places: the deferred VBI (the root $82CD and
; the mode's handler), DLI#3 (one monster a frame) and the main thread,
; which waits between passes. Two consoles must run that work in the same
; order whatever their timing, so:
;
;   - the interrupts run sim work only while the main thread is parked in
;     NET_PARK, one of its waits (patched: tools/patches.py, PARK sites);
;   - a tick is one VBI's sim work: NET_DVBI runs it when main is parked,
;     DLI#3 has done the last tick's monster, and the peer's input for the
;     tick is here (NET_GATE). Otherwise the frame is dropped: the display
;     keeps going (DROP_DISPLAY), the sim stands still;
;   - DLI#3's monster runs in its own DLI when main is parked by then, or
;     from the next VBI (RUN_D3) when not;
;   - NET_PARK returns after a tick, at a fixed line after the VBI's sim
;     ended, so main runs at the same beam position on every console: the
;     game reads its collision registers, and they come from what was drawn.
;
; Sequence of sim work, the same on every console: VBI(T), main up to its
; next wait, DLI#3(T), VBI(T+1), ...
;
; What the game read from the hardware it now reads from registers the
; tick fills (synthetic, zero page or page 3): RTCLOK (SYN_CLKLO/HI), the
; pots (SYN_POT), the triggers (SYN_TRIG, SYN_TTRIG), the collisions
; (SYN_COLL), POKEY RANDOM (RND_*); the keypad's code reaches $19 from the
; tick's record.

V_SIM           = 4             ; VCOUNT the game's VBI starts at on a tick
MAIN_PAD        = 20            ; VCOUNT from the VBI's end to main resuming
DLI_WIN_LO      = 62            ; VCOUNT: no pump step starts from here (a
DLI_WIN_HI      = 89            ;   step can run ~13 counts) until DLI#3's
                                ;   line (85) is past

        .segment "CODE"

; ---------------------------------------------------------------------------
; NET_BOOT -- the cart header's start vector ($BFFE): the BIOS has cleared
; the hardware and set its vectors. The session (or, in test builds, SOLO
; lockstep), then the game's own cold start on both consoles alike.
.proc NET_BOOT
        sei
        cld
        ldx     #$FF
        txs
        lda     #0
        sta     ANTIC_NMIEN
        sta     POKEY_IRQEN
        lda     #$04            ; pots on: a 5200 reads a pot that is off
        sta     GTIA_CONSOL     ;   as 228, a stick held down
        lda     #0
        ldx     #$3F
:       sta     NET_ACTIVE,x    ; the STAT block
        dex
        bpl     :-
        ; the BIOS's RAM vectors: with $BFFD = $FF it jumps here without
        ; them (the game installs its own table, $82E6); the screens set
        ; the rest (UI_INIT)
        ldx     #VEC_N-1
:       lda     BIOS_VECS,x
        sta     $0200,x
        dex
        bpl     :-
        jsr     NET_SESSION
        ; ---- handover: the game's cold start
        sei
        lda     #0
        sta     ANTIC_NMIEN
        sta     POKEY_IRQEN
        ldx     #7
:       sta     POKEY_AUDF1,x
        dex
        bpl     :-
        ldx     #$FF
        txs
        lda     #$04
        sta     GTIA_CONSOL
        jmp     G_COLD
.endproc

        .segment "RODATA"
; VIMIRQ, VVBLKI, VVBLKD, VDSLST, VKYBDI, VKYBDF: the BIOS's own (as the
; game's table at $82E6 has them, but the deferred VBI and the keypad's)
BIOS_VECS:
        .word   BIOS_IRQ, BIOS_IVBI, BIOS_XITVBL, BIOS_XITVBL, BIOS_KEYI, BIOS_XITVBL
VEC_N = * - BIOS_VECS
        .segment "CODE"

; NET_POST -- the game's cold start, after its RAM clear and its vectors
; ($8323: JSR $8C54 comes here). NMIs are off. The engine armed at tick 0,
; then the game's graphics as before.
.proc NET_POST
        jsr     LS_START
        jmp     G_GRAPHGEN
.endproc

; ---------------------------------------------------------------------------
; NET_DVBI -- the game's VVBLKD (vector table $82EA). The BIOS's immediate
; VBI has run (and pushed A, X, Y): the shadows are in the hardware.
.proc NET_DVBI
        cld
        inc     NET_FRAMES
        bne     :+
        inc     NET_FRAMES+1
:       lda     NET_ACTIVE
        bne     :+
        jmp     G_ROOTVBI       ; not armed yet: the game as it was
:       ldx     #3              ; main's pump may be mid-step: keep its
:       lda     ZP_T1,x         ;   scratch for it
        sta     GSAVE,x
        dex
        bpl     :-
        lda     ZP_PTR
        sta     ZPSAVE
        lda     ZP_PTR+1
        sta     ZPSAVE+1
        jsr     COLL_CAPTURE    ; what the frame just drawn collided
        lda     #0
        sta     FR_SIM
.ifdef NEG_PARK
        lda     #1              ; det-neg: sim work whether main waits or not
.else
        lda     PARKED
.endif
        bne     :+
        lda     DROP_PARK       ; main is busy: no sim work now
        cmp     #$FF
        beq     @drop
        inc     DROP_PARK
        jmp     @drop
:       lda     D3_PEND         ; DLI#3 owes the last tick its monster
        beq     @gate
        jsr     RUN_D3
        lda     D3_VBI
        cmp     #$FF
        beq     @drop
        inc     D3_VBI
        jmp     @drop           ; this frame's start line is gone
@gate:  lda     REBASE_REQ      ; main has a resync's rebase to do first
        bne     @drop
        inc     GATE_N
        jsr     NET_GATE        ; C set: tick T is fed and runs now
        bcc     @drop
        ; ---- tick T: the game's VBI, from the same line on every console
        lda     #V_SIM
        jsr     ALIGN
        bcc     :+
        lda     SIM_LATE
        cmp     #$FF
        beq     :+
        inc     SIM_LATE
:       lda     #0
        sta     PARKED          ; main runs once this VBI is over
        lda     #1
        sta     FR_SIM
        lda     G_PAUSED
        sta     NETP
        lda     #>@back         ; the game's VBI leaves through pla tay
        pha                     ;   pla tax pla rti ($FCB2): a frame to
        lda     #<@back         ;   come back to (RTI takes the address
        pha                     ;   as pushed, no +1)
        php
        pha
        pha
        pha
        jmp     G_ROOTVBI
@back:  lda     ANTIC_VCOUNT
        sta     V_END
        jsr     NET_AFTER       ; the network side of tick T
        inc     TICKED          ; main may go (NET_PARK)
        jmp     VBI_OUT
@drop:  jsr     DROP_DISPLAY
        jsr     NET_IDLE        ; the network side of a dropped frame
        ; fall through
.endproc

; VBI_OUT -- main's scratch back, and out through the BIOS.
.proc VBI_OUT
        ldx     #3
:       lda     GSAVE,x
        sta     ZP_T1,x
        dex
        bpl     :-
        lda     ZPSAVE
        sta     ZP_PTR
        lda     ZPSAVE+1
        sta     ZP_PTR+1
        jmp     BIOS_XITVBL
.endproc

; DROP_DISPLAY -- a frame with no sim: what the VBI does for the display
; alone. CHBASE and CONSOL as the root VBI; in a dungeon, the play VBI's
; display tail (colours, P/M positions: the DLIs moved them) with NETP set,
; which makes it leave before the doors and bullets.
.proc DROP_DISPLAY
        lda     G_CHBASE
        sta     ANTIC_CHBASE
        jsr     CONSOL_HW
        lda     #1
        sta     NETP
        lda     G_HANDLER+1
        cmp     #>H_PLAY
        bne     @title
        lda     G_HANDLER
        cmp     #<H_PLAY
        bne     @out
        lda     #0
        sta     G_DLICNT
        lda     G_MODE6DA
        bne     @out
        lda     G_PAUSED
        bne     @tail
        lda     B_SDLSTL
        cmp     #<DL_PLAY
        bne     @out
        lda     B_SDLSTH
        cmp     #>DL_PLAY
        bne     @out
        lda     G_NODLI
        bne     @out
@tail:  lda     #>@back
        pha
        lda     #<@back
        pha
        php
        pha
        pha
        pha
        jmp     G_DISPTAIL
@back:  rts
@title: cmp     #>H_TITLE
        bne     @out
        lda     G_HANDLER
        cmp     #<H_TITLE
        bne     @out
        lda     #0
        sta     G_DLICNT
@out:   rts
.endproc

; RUN_D3 -- DLI#3's sim part for the last tick, called from the VBI (main
; did not park in time for the DLI). Its code ends in pla tay pla tax pla
; rti: a frame to come back to.
.proc RUN_D3
        lda     #1
        sta     D3_RUN
        lda     #>@back
        pha
        lda     #<@back
        pha
        php
        pha
        pha
        pha
        jmp     G_D3ENTRY
@back:  lda     #0
        sta     D3_RUN
        sta     D3_PEND
        rts
.endproc

; NET_D3 -- DLI#3 at $9C84, past its display work (colours, the radar's
; multiplex): the sim part runs if this frame follows a tick and main is
; parked, or when RUN_D3 calls it; otherwise it is owed (D3_PEND) or, in a
; frame with no tick, not due at all.
.proc NET_D3
        lda     D3_RUN
        bne     @run
        lda     FR_SIM
        beq     @skip
.ifndef NEG_PARK
        lda     PARKED
        beq     @owe
.endif
@run:   ldx     #$50            ; what $9C84 did
        ldy     #$05
        jmp     G_D3SIM
@owe:   lda     #1
        sta     D3_PEND
@skip:  jmp     G_DLIX
.endproc

; NET_D1 -- DLI#1's snapshot of M0PL/M1PL (player shoots player), kept
; aside: it counts only from a frame that follows a tick, and reaches
; $A8/$A9 at the next tick (LS_FEED).
.proc NET_D1
        lda     GTIA_M0PL
        sta     HOLD_A8
        lda     GTIA_M0PL+1
        sta     HOLD_A9
        lda     FR_SIM
        beq     :+
        sta     A8_NEW
:       rts
.endproc

; COLL_CAPTURE -- at each VBI, before anything clears them: the collision
; registers hold exactly the frame just drawn (every VBI clears them here).
; If that frame followed a tick they are ORed into COLL_ACC, the game's
; view since its own last HITCLR; a dropped frame's drawing never counts,
; even while the game itself would let them pile up (paused, between
; screens). The game reads SYN_COLL, which changes only at a tick
; (COLL_PUBLISH): main and the CRC never see it move under them.
.proc COLL_CAPTURE
        lda     FR_SIM
        beq     @clr
        ldx     #15
:       lda     GTIA_M0PF,x
        ora     COLL_ACC,x
        sta     COLL_ACC,x
        dex
        bpl     :-
@clr:   sta     GTIA_HITCLR
        rts
.endproc

; COLL_PUBLISH -- at a tick, before the game's VBI: what the game reads.
.proc COLL_PUBLISH
        ldx     #15
:       lda     COLL_ACC,x
        sta     SYN_COLL,x
        dex
        bpl     :-
        rts
.endproc

; NET_HITCLR_V -- the play VBI's own HITCLR ($948A): the game's view
; starts over. Keeps A and the flags (the VBI's exit follows).
.proc NET_HITCLR_V
        php
        pha
        sta     GTIA_HITCLR
        lda     #0
        ldx     #15
:       sta     COLL_ACC,x
        dex
        bpl     :-
        pla
        plp
        rts
.endproc

; NET_HITCLR -- the main thread's HITCLR (four sites): clear the hardware,
; the game's view and the copy it reads. Keeps A, X, Y and the flags.
.proc NET_HITCLR
        php
        pha
        txa
        pha
        sta     GTIA_HITCLR
        lda     #0
        ldx     #15
:       sta     SYN_COLL,x
        sta     COLL_ACC,x
        dex
        bpl     :-
        pla
        tax
        pla
        plp
        rts
.endproc

; NET_KEY -- the game's VKYBDF ($82F0): A = the BIOS's code. Kept for the
; next capture; the tick writes $19/$26/$04 as $82C2 did.
.proc NET_KEY
        cmp     #$10
        bcs     :+
        sta     KEY_LATCH
:       jmp     BIOS_XITVBL
.endproc

; NET_CONSOL -- the root VBI's CONSOL store ($82E0): A = 4 | (clock & 1),
; the stock keypad alternation. In a match each player's keypad is on
; controller 1, so the scan stays there.
.proc NET_CONSOL
        ldx     NET_MODE
        cpx     #1
        bne     :+
        lda     #$04
:       sta     GTIA_CONSOL
        rts
.endproc

; CONSOL_HW -- a dropped frame's CONSOL: as the last tick left it.
.proc CONSOL_HW
        lda     SYN_CLKLO
        and     #1
        ora     #$04
        jmp     NET_CONSOL
.endproc

; ---------------------------------------------------------------------------
; ALIGN -- A = a VCOUNT: return at the start of the line after the first
; line of that count, the same cycle on every console (C clear). C set: we
; were already in or past it (up to 63 counts), and return at once. Uses
; only registers (the VBI and main both call it). Clobbers A, X, Y.
.proc ALIGN
        tax                     ; X = the count
        tay
        dey                     ; Y = the count before it
        bpl     @w
        ldy     #130
@w:     cpx     ANTIC_VCOUNT
        beq     @late
        txa                     ; A = VCOUNT - count, mod 131
        eor     #$FF
        sec
        adc     ANTIC_VCOUNT
        bcs     :+
        adc     #131
:       cmp     #64
        bcc     @late           ; 1..63 counts past it
        cpy     ANTIC_VCOUNT
        bne     @w
@p:     cpx     ANTIC_VCOUNT    ; in the count before: wait for the change
        bne     @p
        sta     ANTIC_WSYNC
        clc
        rts
@late:  sec
        rts
.endproc

; ---------------------------------------------------------------------------
; NET_PARK -- the main thread waits here for one tick (from the patched
; waits, PARK_* below). The CRC's slice for this tick is folded first (the
; sim stands still while main is parked, and this is main's idle time);
; then the pump runs until a VBI has run a tick, and main goes on at a
; fixed line after that VBI. Keeps A, X, Y; the flags are the callers'.
.proc NET_PARK
        sta     PK_A
        stx     PK_X
        sty     PK_Y
        tsx
        stx     PK_SP           ; (a resync takes main from here)
        lda     $0101,x         ; (tests: where it parks)
        sta     PARK_SITE
        lda     $0102,x
        sta     PARK_SITE+1
        lda     PK_A
        lda     NET_ACTIVE
        beq     pk_out
        cld
        jsr     LS_PARKED       ; the tick's epilogue that main owns
RESUME:
        lda     TICKED
        sta     PK_T
        lda     #1
        sta     PARKED
pk_spin:
        lda     ANTIC_VCOUNT    ; the DLIs' lines: wait out each line on
        cmp     #DLI_WIN_LO     ;   WSYNC, so a DLI that lands while main
        bcc     pk_pump         ;   is parked always enters at the same
        cmp     #DLI_WIN_HI     ;   cycle (DLI#1 moves sprites mid-line,
        bcs     pk_pump         ;   and collisions come from the picture)
        sta     ANTIC_WSYNC
        jmp     pk_chk
pk_pump:
        lda     REBASE_REQ
        ora     RS_ENDP
        beq     :+
        jsr     RS_REBASE       ; a resync's rebase, between pump steps
:       jsr     PUMP_STEP
pk_chk: lda     TICKED
        cmp     PK_T
        beq     pk_spin
        ; ---- a tick ran: on at V_END + MAIN_PAD
        lda     V_END
        clc
        adc     #MAIN_PAD
        cmp     #131
        bcc     :+
        sbc     #131
:       sta     LATE_T
        jsr     ALIGN
        bcc     pk_out
        lda     LATE_T          ; (where: the line wanted, the line it was)
        sta     LATE_INFO
        lda     ANTIC_VCOUNT
        sta     LATE_INFO+1
        lda     MAIN_LATE
        cmp     #$FF
        beq     pk_out
        inc     MAIN_LATE
pk_out:   lda     PK_A
        ldx     PK_X
        ldy     PK_Y
        rts
.endproc

; ---------------------------------------------------------------------------
; POKEY RANDOM is a free-running counter: two consoles never read the same
; value. Every read the game makes goes through one of these instead, which
; step a sim-space generator (seeded from START, in the CRC and the resync
; image). Each keeps X, Y and the flags the replaced instruction would have
; left alone; the generator is shifts and EORs, so decimal mode cannot
; touch it.

; RND_LDA -- lda $E80A: A = value, N/Z from it, C/V/D kept.
.proc RND_LDA
        php
        jsr     PRNG_NEXT
        plp
        lda     RNDVAL
        rts
.endproc

; RND_LDY -- ldy $E80A: Y = value, N/Z from it, A/C/V kept.
.proc RND_LDY
        php
        pha
        jsr     PRNG_NEXT
        pla
        plp
        ldy     RNDVAL
        rts
.endproc

; RND_AND -- and $E80A: A &= value, N/Z from it, C/V kept.
.proc RND_AND
        php
        pha
        jsr     PRNG_NEXT
        pla
        plp
        and     RNDVAL
        rts
.endproc

; RND_ADC -- adc $E80A: A += value + C (decimal mode as set), flags as ADC.
.proc RND_ADC
        php
        pha
        jsr     PRNG_NEXT
        pla
        plp
        adc     RNDVAL
        rts
.endproc

; PRNG_NEXT -- xorshift16 (7, 9, 8); RNDVAL = A = the new high byte. Keeps
; X and Y.
.proc PRNG_NEXT
        lda     RNG_HI
        lsr     a
        lda     RNG_LO
        ror     a
        eor     RNG_HI
        sta     RNG_HI
        ror     a
        eor     RNG_LO
        sta     RNG_LO
        eor     RNG_HI
        sta     RNG_HI
        sta     RNDVAL
        rts
.endproc

; ---------------------------------------------------------------------------
; The park sites (tools/patches.py, PARK). Each is one of the main thread's
; waits, now exactly one NET_PARK per pass of its loop: what the loop waited
; for can change only at a tick, and the tick comes only while main waits.

; P_87D4 -- a loop's call of the in-game keypad check ($87D4: PAUSE, *,
; START, and the game-over test), once a pass: park, then the call.
.proc P_87D4
        jsr     NET_PARK
        jmp     G_KEYCHK
.endproc

; P_8960 -- the high-score screen's pass ($88E1): $19 was just set to $FF;
; park (the tick may bring a key), then its keypad and fire checks.
.proc P_8960
        jsr     NET_PARK
        jmp     G_HSCHK
.endproc

; P_A7DF -- (unused: the pause loop parks through its $87D4 call)

; P_FRAME -- lda $02 / cmp $02 / beq *-2: one frame (five sites). What
; follows each sets A and the flags before it reads them.
.proc P_FRAME
        jmp     NET_PARK
.endproc

; P_A093 -- the main loop's wait: lda $02 / cmp $7D (then beq back here).
.proc P_A093
        jsr     NET_PARK
        lda     SYN_CLKLO
        cmp     $7D
        rts
.endproc

; P_AA67 -- the Worluk's loop: lda $02 / cmp $067C (then beq on).
.proc P_AA67
        jsr     NET_PARK
        lda     SYN_CLKLO
        cmp     $067C
        rts
.endproc

; P_A8C5 -- the Wizard's loop: lda $BD / cmp #5 (then bne on).
.proc P_A8C5
        jsr     NET_PARK
        lda     $BD
        cmp     #5
        rts
.endproc

; P_W26 -- the title: ldx $26 / bne *-2 / ldx #$FF (the key's debounce).
.proc P_W26
@w:     ldx     G_KEYDB
        beq     @out
        jsr     NET_PARK
        jmp     @w
@out:   ldx     #$FF
        rts
.endproc

; P_A394 -- lda $0606,x / cmp #$FF / bne *-5: slot X freed (X kept).
.proc P_A394
@w:     lda     $0606,x
        cmp     #$FF
        beq     @out
        jsr     NET_PARK
        jmp     @w
@out:   rts
.endproc

; P_A88D -- lda $06B5 / bne *-3 (A = 0, Z set on the way out).
.proc P_A88D
@w:     lda     $06B5
        beq     @out
        jsr     NET_PARK
        jmp     @w
@out:   rts
.endproc

; P_A918 -- the Wizard's end: lda $0606 / cmp #$FF, then bne back to its
; loop's top ($A911). Park only when it goes round again.
.proc P_A918
        lda     $0606
        cmp     #$FF
        beq     @out
        jsr     NET_PARK
        lda     $0606
        cmp     #$FF
@out:   rts
.endproc

; ---------------------------------------------------------------------------
        .segment "SESCODE"

; NET_SESSION -- from NET_BOOT: the session (or, in test builds, SOLO
; lockstep), leaving NET_MODE, NET_ROLE, NET_DELAY and the seed in page 3.
.proc NET_SESSION
.if ::BUILD_KIND = 1
        jsr     SES_MAIN
        jsr     UI_OFF
        lda     NET_MODE
        bne     @out
        ; local: the stock game on this console, a seed of its own
        lda     #0
        sta     NET_DELAY
        sta     NET_ROLE
        lda     FN_ACKS
        eor     B_RTCLOKL
        sta     SEED_LO
        lda     B_RTCLOKH
        sta     SEED_HI
.elseif ::BUILD_KIND = 2
        lda     #2
        sta     NET_MODE
        lda     #SOLO_DELAY
        sta     NET_DELAY
        lda     #0
        sta     NET_ROLE
        lda     #$E1
        sta     SEED_LO
        lda     #$AC
        sta     SEED_HI
.else
        lda     #0
        sta     NET_MODE
        sta     NET_DELAY
        sta     NET_ROLE
        lda     #$E1
        sta     SEED_LO
        lda     #$AC
        sta     SEED_HI
.endif
@out:   rts
.endproc
        .segment "CODE"
