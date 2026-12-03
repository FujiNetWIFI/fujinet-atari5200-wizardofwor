; lockstep.s -- delay-based input lockstep for Wizard of Wor.
;
; One tick is one VBI's sim work (hooks.s): NET_DVBI runs it when the main
; thread is parked and DLI#3 has done the last tick's monster. Per tick:
;
;   NET_GATE   (VBI, before the game's VBI: no network-dependent time here,
;              hooks.s aligns the start after it)
;              capture  local input -> LOC_RING[T+d], INPUT(T+d) queued
;              gate     the peer's input for T here? If not, the frame is
;                       dropped: the display goes on, the sim does not
;              feed     both seats' records into the game's registers
;   the game's VBI
;   NET_AFTER  (VBI, after it) T++, and the network's side: the CRC record,
;              telemetry, resync asks and pushes
;   main       runs to its next wait: NET_PARK folds that tick's CRC slice
;              (LS_PARKED) and pumps the network until the next tick
;
; Seats: host = the waiting player = seat 0 = slot 0 (controller 1's
; Worrior); guest = seat 1 = slot 1. Each player uses their own port 1.

LS_TIMEOUT      = 10*60         ; frames without the peer's input: lost
RS_HOLD_TMO     = 20*60         ; frames held for a resync: lost

        .segment "CODE"

; ---------------------------------------------------------------------------
; NET_GATE -- C set: tick T is fed and runs now. C clear: drop this frame.
; From NET_DVBI, main parked (the VBI keeps ZP_T1..T4 and ZP_PTR for it).
.proc NET_GATE
        lda     NET_DROPPED
        beq     :+
        jmp     LS_GONE
:       lda     RS_PUSHING      ; host: streaming a push, the sim held
        bne     @skip
        lda     RESYNC_HOLD     ; guest: frozen until END
        beq     :+
        lda     #1
        sta     HOLD_ACK        ; the pump may write the sim now
        jsr     LS_HOLD_STEP
        jmp     @skip
:       lda     RS_ENDP         ; guest: END is in, main rebases first
        bne     @skip
        lda     RS_PEND         ; host: a push is wanted -- main is parked
        beq     :+              ;   here, so its context can go with it
        lda     NET_ROLE
        bne     :+
        jsr     RS_PENDING
        lda     RS_PUSHING
        bne     @skip
:       lda     CAP_DONE
        bne     :+
        jsr     LS_CAPTURE
        lda     CAP_DONE
        beq     @skip           ; no room on the wire yet: try next frame
:
.if ::STALL_N > 0
        jsr     LS_STALL        ; det B: dropped frames now and then
        bcs     @skip
.endif
        lda     NET_MODE
        cmp     #1
        bne     @feed
        ; ---- the peer's input for T: WM - T >= 0 (8 bits: the pump only
        ; ever moves the watermark a few ticks ahead of us)
        lda     RMT_WM_LO
        sec
        sbc     TICK_LO
        jsr     TM_LEAD         ; (telemetry; keeps A, N from A)
        bpl     @run
        jsr     LS_WAITING      ; may never return (LS_GONE)
        jmp     @skip
@run:   cmp     #16
        bcc     :+
        lda     #15
:       sta     HUD_LEAD
        lda     #$FF
        sta     LS_WAIT0+1      ; not waiting
@feed:  jsr     LS_FEED
        lda     TICK_LO
        sta     FED_LO
        lda     TICK_HI
        sta     FED_HI
        sec
        rts
@skip:  lda     HUD_STL
        cmp     #$FF
        beq     :+
        inc     HUD_STL
:       clc
        rts
.endproc

; LS_WAITING -- the gate found no input from the peer for T. Count the wait
; in frames; give up after LS_TIMEOUT.
.proc LS_WAITING
        jsr     LS_NOW          ; ZP_T1/ZP_T2 = NET_FRAMES
        lda     LS_WAIT0+1
        cmp     #$FF
        bne     :+
        lda     ZP_T1           ; the first frame of this wait
        sta     LS_WAIT0
        lda     ZP_T2
        sta     LS_WAIT0+1
        rts
:       lda     ZP_T1
        sec
        sbc     LS_WAIT0
        sta     ZP_T1
        lda     ZP_T2
        sbc     LS_WAIT0+1
        cmp     #>LS_TIMEOUT
        bcc     @out
        bne     @lost
        lda     ZP_T1
        cmp     #<LS_TIMEOUT
        bcc     @out
@lost:  lda     #0
        sta     PEER_WHY        ; we timed out, no clean goodbye
        lda     #1
        sta     NET_DROPPED
        jmp     LS_GONE
@out:   rts
.endproc

; LS_NOW -- ZP_T1/ZP_T2 = NET_FRAMES (the VBI moves it: tear-safe).
.proc LS_NOW
:       lda     NET_FRAMES+1
        sta     ZP_T2
        lda     NET_FRAMES
        sta     ZP_T1
        lda     NET_FRAMES+1
        cmp     ZP_T2
        bne     :-
        rts
.endproc

; ---------------------------------------------------------------------------
; LS_START -- arm the engine at tick 0, from the game's cold start after its
; RAM clear (NET_POST; NMIs are off, zero page is all 0).
.proc LS_START
        ldx     #RING_N*REC_LEN-1
:       lda     NEUTRAL,x
        sta     RMT_RING,x
        sta     LOC_RING,x
        dex
        bpl     :-
        lda     #0
        sta     TICK_LO
        sta     TICK_HI
        sta     NET_DROPPED
        sta     PEER_SCR
        sta     RESYNC_HOLD
        sta     RS_PEND
        sta     RS_PUSHING
        sta     RS_ENDP
        sta     RS_ASK
        sta     HOLD_ACK
        sta     REBASE_REQ
        sta     HUD_STL
        sta     HUD_HLD
        sta     HUD_RSY
        sta     CRC_MIS
        sta     PUMP_ST
        sta     PUMP_BUSY
        sta     CAP_DONE
        sta     POST_PEND
        sta     CRC_SEND
        sta     TM_DUE
        sta     PEER_CK_NEW
        sta     PARKED
        sta     TICKED
        sta     D3_PEND
        sta     D3_RUN
        sta     FR_SIM
        sta     A8_NEW
        sta     MAIN_LATE
        sta     SIM_LATE
        sta     DROP_PARK
        sta     D3_VBI
        sta     SYN_CLKLO
        sta     SYN_CLKHI
        sta     NETP
        sta     HOLD_A8
        sta     HOLD_A9
        ldx     #15
:       sta     SYN_COLL,x
        sta     COLL_ACC,x
        dex
        bpl     :-
        lda     #$FF
        sta     KEY_LATCH
        sta     CK_NEXT
        sta     LS_WAIT0+1
        jsr     LS_NEUTRAL_SYN
        lda     NET_DELAY
        sec
        sbc     #1
        sta     RMT_WM_LO       ; ticks 0..d-1 are known: neutral
        lda     #0
        sbc     #0
        sta     RMT_WM_HI       ; d = 0 (local): WM = -1
        jsr     RS_CLR_CRC
        ; the sim's RANDOM from the server's seed: both consoles run the
        ; same sequence, a new one every match (never 0: xorshift sticks)
        lda     SEED_LO
        sta     RNG_LO
        lda     SEED_HI
        sta     RNG_HI
        ora     RNG_LO
        bne     :+
        lda     #$A5
        sta     RNG_LO
:       lda     #0
        sta     RNDVAL
        ; fuzz streams, per side, so a rig is reproducible
        lda     #$34
        ldx     #$12
        ldy     NET_ROLE
        beq     :+
        lda     #$78
        ldx     #$56
:       sta     FUZ_LO
        stx     FUZ_HI
        lda     #$78
        sta     FUZ2_LO
        lda     #$56
        sta     FUZ2_HI
        lda     #$E1
        sta     JIT_LO
        lda     #$AC
        sta     JIT_HI
        lda     #0
        sta     STALL_CNT
        sta     PING_OUT
        sta     TM_RTT
        jsr     TM_OPEN
        ldx     #5
:       lda     NEUTRAL,x
        sta     FUZ_CUR,x
        dex
        bpl     :-
        lda     #1
        sta     NET_ACTIVE
        rts
.endproc

; LS_NEUTRAL_SYN -- the input registers as idle controllers read.
.proc LS_NEUTRAL_SYN
        lda     #POT_MID
        sta     SYN_POT
        sta     SYN_POT+1
        sta     SYN_POT+2
        sta     SYN_POT+3
        lda     #1              ; TRIG: 1 = up
        sta     SYN_TRIG
        sta     SYN_TRIG+1
        sta     SYN_TTRIG
        sta     SYN_TTRIG+1
        rts
.endproc

        .segment "RODATA"
; A neutral record for every slot: pots centred, no buttons, no key.
NEUTRAL:
        .repeat RING_N
        .byte   POT_MID, POT_MID, $00
        .endrepeat
        .segment "CODE"

; ---------------------------------------------------------------------------
; LS_CAPTURE -- this console's input for tick T+d into LOC_RING, and out on
; the wire (net) or into the other seat's ring (SOLO). Sets CAP_DONE, or
; leaves it clear when the wire has no room yet (the gate drops the frame
; and comes back).
.proc LS_CAPTURE
        lda     NET_MODE
        bne     :+
        lda     #1              ; local: the feed reads the ports live
        sta     CAP_DONE
        rts
:       cmp     #1
        bne     :+
        jsr     TXQ_ROOM        ; INPUT is 8 bytes; never half a frame
        cmp     #8
        bcs     :+
        rts
:       lda     TICK_LO
        clc
        adc     NET_DELAY
        sta     CAP_LO
        lda     TICK_HI
        adc     #0
        sta     CAP_HI
        lda     CAP_LO
        and     #RING_N-1
        jsr     MUL3
        tax                     ; X = local slot
.if ::FUZZ
        ldy     #0              ; our stream
        lda     NET_ROLE
        jsr     LS_FUZZ
        lda     FUZ_CUR
        sta     LOC_RING,x
        lda     FUZ_CUR+1
        sta     LOC_RING+1,x
        lda     FUZ_CUR+2
        sta     LOC_RING+2,x
        jsr     LS_PORT1        ; keep the key latch moving all the same
.else
        jsr     LS_PORT1        ; A = buttons, ZP_T1/T2 = pots
        sta     LOC_RING+2,x
        lda     ZP_T1
        sta     LOC_RING,x
        lda     ZP_T2
        sta     LOC_RING+1,x
.endif
        lda     #1
        sta     CAP_DONE
        lda     NET_MODE
        cmp     #2
        beq     @solo
        ; INPUT: [7][06][tick_lo][tick_hi][potX][potY][btn][0]
        lda     #7
        jsr     TXQ_PUT
        lda     #FT_INPUT
        jsr     TXQ_PUT
        lda     CAP_LO
        jsr     TXQ_PUT
        lda     CAP_HI
        jsr     TXQ_PUT
        lda     LOC_RING,x
        jsr     TXQ_PUT
        lda     LOC_RING+1,x
        jsr     TXQ_PUT
        lda     LOC_RING+2,x
        jsr     TXQ_PUT
        lda     #0
        jsr     TXQ_PUT
        jmp     TXQ_COMMIT
@solo:  ; the other seat: controller 2, or the second fuzz stream
.if ::FUZZ
        ldy     #3
        lda     #1
        jsr     LS_FUZZ
        lda     FUZ_CUR+3
        sta     RMT_RING,x
        lda     FUZ_CUR+4
        sta     RMT_RING+1,x
        lda     FUZ_CUR+5
        sta     RMT_RING+2,x
.else
        lda     B_PADDL0+2
        sta     RMT_RING,x
        lda     B_PADDL0+3
        sta     RMT_RING+1,x
        lda     GTIA_TRIG0+1
        cmp     #1
        lda     #0
        rol     a
        eor     #1
        sta     RMT_RING+2,x
.endif
        lda     CAP_LO
        sta     RMT_WM_LO
        lda     CAP_HI
        sta     RMT_WM_HI
        rts
.endproc

; LS_PORT1 -- controller 1 as a record: ZP_T1/ZP_T2 = pots (the BIOS's
; copies), A = buttons with the key the keypad interrupt left since the last
; capture (taken). Keeps X.
.proc LS_PORT1
        lda     B_PADDL0
        sta     ZP_T1
        lda     B_PADDL0+1
        sta     ZP_T2
        lda     #0
        sta     ZP_T3
        lda     GTIA_TRIG0
        bne     :+
        lda     #BTN_TRIG
        sta     ZP_T3
:       lda     KEY_LATCH       ; (an NMI: no keypad interrupt lands here)
        ldy     #$FF
        sty     KEY_LATCH
        cmp     #$10
        bcs     :+
        asl     a
        asl     a
        asl     a
        ora     #BTN_KEY
        ora     ZP_T3
        sta     ZP_T3
:       lda     ZP_T3
        rts
.endproc

; MUL3 -- A = A * 3 (A < 86). Keeps X, Y.
.proc MUL3
        sta     ZP_T4
        asl     a
        clc
        adc     ZP_T4
        rts
.endproc

; ---------------------------------------------------------------------------
; LS_FEED -- tick T's two records into the game, and the sim's clock.
.proc LS_FEED
        lda     NET_MODE
        bne     @rings
        jmp     LS_FEED_LOCAL
@rings: lda     TICK_LO
        and     #RING_N-1
        jsr     MUL3
        tax
        ldy     #0
        lda     NET_ROLE
        beq     :+
        ldy     #3              ; guest: ours is seat 1
:       lda     LOC_RING,x
        sta     SEATREC,y
        lda     LOC_RING+1,x
        sta     SEATREC+1,y
        lda     LOC_RING+2,x
        sta     SEATREC+2,y
        tya
        eor     #3
        tay
        lda     RMT_RING,x
        sta     SEATREC,y
        lda     RMT_RING+1,x
        sta     SEATREC+1,y
        lda     RMT_RING+2,x
        sta     SEATREC+2,y
        ; ---- the match rules, on the wire values, the same on both sides:
        ; the host's keys count but # (players) and RESET; the guest's only
        ; PAUSE, and only in a dungeon (the title is the host's)
        lda     SEATREC+2
        and     #BTN_KEY
        beq     @g
        lda     SEATREC+2
        lsr     a
        lsr     a
        lsr     a
        cmp     #BK_HASH
        beq     @d0
        cmp     #BK_RESET
        bne     @g
@d0:    lda     SEATREC+2
        and     #BTN_TRIG
        sta     SEATREC+2
@g:     lda     SEATREC+5
        and     #BTN_KEY
        beq     @pots
        lda     SEATREC+5
        lsr     a
        lsr     a
        lsr     a
        cmp     #BK_PAUSE
        bne     @d1
        lda     G_HANDLER
        cmp     #<H_PLAY
        bne     @d1
        lda     G_HANDLER+1
        cmp     #>H_PLAY
        beq     @pots
@d1:    lda     SEATREC+5
        and     #BTN_TRIG
        sta     SEATREC+5
@pots:  lda     SEATREC
        sta     SYN_POT
        lda     SEATREC+1
        sta     SYN_POT+1
        lda     SEATREC+3
        sta     SYN_POT+2
        lda     SEATREC+4
        sta     SYN_POT+3
        lda     SEATREC+2
        and     #BTN_TRIG
        eor     #BTN_TRIG       ; TRIG: 0 = pressed
        sta     SYN_TRIG
        sta     SYN_TTRIG       ; the title's fire: the host's
        lda     SEATREC+5
        and     #BTN_TRIG
        eor     #BTN_TRIG
        sta     SYN_TRIG+1
        lda     #1
        sta     SYN_TTRIG+1     ;   and never the guest's
        ; ---- the keypad: one code a tick, the host's first
        ldx     #2
        lda     SEATREC+2
        and     #BTN_KEY
        bne     :+
        ldx     #5
        lda     SEATREC+5
        and     #BTN_KEY
        beq     @nokey
:       lda     SEATREC,x
        lsr     a
        lsr     a
        lsr     a
        jsr     LS_KEY
@nokey: lda     #1              ; two players, always
        sta     G_PLAYERS
.ifdef QUICKGAME
        jsr     LS_CLOCK
        jmp     LS_QUICK        ; (after the collisions are published)
.else
        jmp     LS_CLOCK
.endif
.endproc

; LS_FEED_LOCAL -- the stock game on one console: both controllers, live.
.proc LS_FEED_LOCAL
        ldx     #3
:       lda     B_PADDL0,x
        sta     SYN_POT,x
        dex
        bpl     :-
        lda     GTIA_TRIG0
        sta     SYN_TRIG
        sta     SYN_TTRIG
        lda     GTIA_TRIG0+1
        sta     SYN_TRIG+1
        sta     SYN_TTRIG+1
        lda     KEY_LATCH       ; (an NMI: no keypad interrupt lands here)
        ldy     #$FF
        sty     KEY_LATCH
        cmp     #$10
        bcs     LS_CLOCK
        jsr     LS_KEY
        ; fall through
.endproc

; LS_CLOCK -- the sim's RTCLOK (the BIOS's VBI moved it before the game's
; ran), the collisions of the frame after the last tick, and DLI#1's last
; snapshot when it came from such a frame.
.proc LS_CLOCK
        inc     SYN_CLKLO
        bne     :+
        inc     SYN_CLKHI
:       jsr     COLL_PUBLISH
        lda     A8_NEW
        beq     :+
        lda     HOLD_A8
        sta     G_A8
        lda     HOLD_A9
        sta     G_A9
        lda     #0
        sta     A8_NEW
:       rts
.endproc

; LS_KEY -- A = a keypad code: what the game's own handler ($82C2) did.
.proc LS_KEY
        sta     G_KEY
        lda     #3
        sta     G_KEYDB
        sta     B_ATRACT
        rts
.endproc

; ---------------------------------------------------------------------------
; NET_AFTER -- tick T is done (the game's VBI ran): T++, and the network's
; side, whose time varies (hooks.s lines main up after it).
.proc NET_AFTER
.ifdef QUICKGAME
        jsr     LS_QUICK_POST
.endif
        inc     TICK_LO
        bne     :+
        inc     TICK_HI
:       lda     #0
        sta     CAP_DONE
        lda     NET_MODE
        cmp     #1
        bne     @out
        lda     TICK_LO         ; the telemetry, every 128 ticks, off the
        and     #$7F            ;   CRC's ticks
        cmp     #$20
        bne     :+
        lda     #1
        sta     TM_DUE
:       jsr     NET_IDLE
@out:
.if ::JITTER
        jsr     LS_JITTER
.endif
        rts
.endproc

; NET_IDLE -- the network's side of any VBI: what waits for room on the
; wire, the CRC compare, the resync's asks and pushes.
.proc NET_IDLE
        lda     NET_MODE
        cmp     #1
        bne     @out
        lda     NET_ACTIVE
        beq     @out
        lda     NET_DROPPED
        bne     @out
        lda     CRC_SEND
        beq     :+
        jsr     LS_SEND_CRC
:       lda     TM_DUE
        beq     :+
        jsr     TM_SEND
:       jsr     RS_CHECK_PEER   ; the peer's CRC, if the pump has one
        lda     RS_ASK          ; guest: ask the host for a push, once
        beq     :+
        jsr     RS_SEND_ASK
:       lda     RS_PUSHING
        beq     @out
        jsr     RS_PUSH_STEP
@out:   rts
.endproc

; LS_SEND_CRC -- the CRC the main thread recorded (LS_PARKED), when the
; wire has room.
.proc LS_SEND_CRC
        jsr     TXQ_ROOM
        cmp     #7
        bcc     @out
        lda     #0
        sta     CRC_SEND
        lda     #5
        jsr     TXQ_PUT
        lda     #FT_CRC
        jsr     TXQ_PUT
        lda     CRC_TK_LO
        jsr     TXQ_PUT
        lda     CRC_TK_HI
        jsr     TXQ_PUT
        lda     CRC_LO
        jsr     TXQ_PUT
        lda     CRC_HI
        jsr     TXQ_PUT
        jmp     TXQ_COMMIT
@out:   rts
.endproc

; ---------------------------------------------------------------------------
; LS_HOLD_STEP -- guest, resync hold: count the frames; give up after
; RS_HOLD_TMO. The pump writes the chunks; END makes main rebase.
.proc LS_HOLD_STEP
        lda     HUD_HLD
        cmp     #$FF
        beq     :+
        inc     HUD_HLD
:       inc     RS_TO_LO
        bne     :+
        inc     RS_TO_HI
:       lda     RS_TO_HI
        cmp     #>RS_HOLD_TMO
        bcc     @out
        lda     RS_TO_LO
        cmp     #<RS_HOLD_TMO
        bcc     @out
        lda     #0
        sta     PEER_WHY
        sta     RESYNC_HOLD
        lda     #1
        sta     NET_DROPPED
@out:   rts
.endproc

; ---------------------------------------------------------------------------
; LS_PARKED -- main, at NET_PARK, once per tick: the sim stands still while
; main is parked, so this is where the CRC folds (and, in TRACE builds,
; the whole-state checksum for the det gate). The CRC for every 64th tick
; is folded over CK_SLICES parks, CK_STEP bytes each (T & $3F = $21..$3F
; then $00); both consoles fold the same bytes at the same ticks. A resync
; can land mid-fold; CK_NEXT then voids that CRC.
CK_SLICES = 32
CK_DONE   = CK_SLICES
.proc LS_PARKED
.if ::TRACE
        jsr     LS_TRACE
.endif
        lda     TICK_LO
        clc
        adc     #CK_SLICES-1
        and     #$3F
        cmp     #CK_SLICES
        bcs     @out
        tax                     ; the slice: 0..CK_SLICES-1
        bne     :+
        lda     #0
        sta     CRC_LO
        sta     CRC_HI
        sta     CK_NEXT
        sta     CK_REG
        sta     CK_OFF
        sta     CK_OFF+1
:       cpx     CK_NEXT
        bne     @out
        lda     #<CK_STEP
        sta     ZP_T3
        lda     #>CK_STEP
        sta     ZP_T4
        jsr     IMG_FOLD
        inc     CK_NEXT
        lda     CK_NEXT
        cmp     #CK_DONE
        bne     @out
        lda     #$FF            ; complete: the record for this tick, and
        sta     CK_NEXT         ;   out on the wire (NET_IDLE)
        lda     TICK_LO
        sta     CRC_TK_LO
        lda     TICK_HI
        sta     CRC_TK_HI
        jsr     RS_RECORD_CRC
        lda     #1
        sta     CRC_SEND
@out:   rts
.endproc

.if ::TRACE
; LS_TRACE -- TRACE builds: the whole CRC image's checksum at every park,
; for the det gate's Lua tap (TRACE_TICK_HI is written last).
.proc LS_TRACE
        lda     CRC_LO
        pha
        lda     CRC_HI
        pha
        lda     CK_REG
        pha
        lda     CK_OFF
        pha
        lda     CK_OFF+1
        pha
        lda     #0
        sta     CRC_LO
        sta     CRC_HI
        sta     CK_REG
        sta     CK_OFF
        sta     CK_OFF+1
        lda     #<CK_TOTAL
        sta     ZP_T3
        lda     #>CK_TOTAL
        sta     ZP_T4
        jsr     IMG_FOLD
        lda     CRC_LO
        sta     TRACE_LO
        lda     CRC_HI
        sta     TRACE_HI
        lda     TICK_LO
        sta     TRACE_TICK_LO
        lda     TICK_HI
        sta     TRACE_TICK_HI
        pla
        sta     CK_OFF+1
        pla
        sta     CK_OFF
        pla
        sta     CK_REG
        pla
        sta     CRC_HI
        pla
        sta     CRC_LO
        rts
.endproc
.endif

; ---------------------------------------------------------------------------
; Telemetry. Every 128 ticks each console sends the relay a PING whose
; payload says how the link is doing; any relay answers it with a PONG
; (timed here), wow-relay also logs it. Nothing in it touches the sim.
;   [B1] tick(2) NET_FRAMES(2) lead_min lead_max rtt tx fast worst
;        probe_min probe_avg probe_max tmo slip

; TM_LEAD -- A = RMT_WM - T at the gate (signed): widen this window's
; range. Keeps A; N and Z from it on the way out.
.proc TM_LEAD
        sta     ZP_T3
        sec
        sbc     TM_LMIN
        bvc     :+
        eor     #$80
:       bpl     :+              ; A >= min
        lda     ZP_T3
        sta     TM_LMIN
:       lda     ZP_T3
        sec
        sbc     TM_LMAX
        bvc     :+
        eor     #$80
:       bmi     :+              ; A < max
        lda     ZP_T3
        sta     TM_LMAX
:       lda     ZP_T3
        rts
.endproc

; TM_SEND -- queue the report and open the next window. Room for an INPUT
; stays: without it the report waits for the next frame.
.proc TM_SEND
        jsr     TXQ_ROOM
        cmp     #TM_LEN+1+8
        bcs     :+
        rts
:       lda     #0
        sta     TM_DUE
        jsr     LS_NOW          ; ZP_T1/ZP_T2 = NET_FRAMES
        lda     #TM_LEN
        jsr     TXQ_PUT
        lda     #FT_PING
        jsr     TXQ_PUT
        lda     #TM_MAGIC
        jsr     TXQ_PUT
        lda     TICK_LO
        jsr     TXQ_PUT
        lda     TICK_HI
        jsr     TXQ_PUT
        lda     ZP_T1
        jsr     TXQ_PUT
        lda     ZP_T2
        jsr     TXQ_PUT
        ldx     #0
:       lda     TM_LMIN,x       ; lead min, max, then rtt, tx, fast, worst
        jsr     TXQ_PUT         ;   (keeps X)
        inx
        cpx     #6
        bne     :-
        lda     PRB_MIN
        jsr     TXQ_PUT
        lda     PRB_AVG
        jsr     TXQ_PUT
        lda     PRB_MAX
        jsr     TXQ_PUT
        lda     DIAG_TMO
        jsr     TXQ_PUT
        lda     DIAG_SLIP
        jsr     TXQ_PUT
        jsr     TXQ_COMMIT
        lda     ZP_T1
        sta     PING_T0
        lda     #1
        sta     PING_OUT
        ; fall through: the next window
.endproc

; TM_OPEN -- a new report window.
.proc TM_OPEN
        lda     #$7F
        sta     TM_LMIN
        lda     #$80
        sta     TM_LMAX
        lda     #0
        sta     TM_TX
        sta     TM_FAST
        sta     TM_SMAX
        rts
.endproc

; ---------------------------------------------------------------------------
.if ::FUZZ
FUZZ_FROM       = 400           ; the scripted start ends here

; LS_FUZZ -- A = seat, Y = FUZ_CUR offset (0 our stream, 3 the SOLO peer's):
; that seat's record for tick CAP. Before FUZZ_FROM a script plays the
; title (FZ_TAB); then each seat gets a new random stick every 8 ticks
; (one of the four directions, or centred), the fire button often, and a
; key now and then (digits mostly; PAUSE twice in a row). Keeps X.
.proc LS_FUZZ
        sta     ZP_T3
        stx     ZP_T4
        lda     CAP_LO
        cmp     #<FUZZ_FROM
        lda     CAP_HI
        sbc     #>FUZZ_FROM
        bcs     @fuzz
        ; scripted: FZ_TAB entries of seat, from, to, button byte
        lda     #0
        sta     FUZ_CUR+2,y
        lda     #POT_MID
        sta     FUZ_CUR,y
        sta     FUZ_CUR+1,y
        ldx     #0
@e:     lda     FZ_TAB,x
        bpl     :+
        jmp     @out
:       cmp     ZP_T3
        bne     @next
        lda     CAP_LO
        cmp     FZ_TAB+1,x
        lda     CAP_HI
        sbc     FZ_TAB+2,x
        bcc     @next
        lda     CAP_LO
        cmp     FZ_TAB+3,x
        lda     CAP_HI
        sbc     FZ_TAB+4,x
        bcs     @next
        lda     FZ_TAB+5,x
        sta     FUZ_CUR+2,y
@next:  txa
        clc
        adc     #6
        tax
        jmp     @e
@fuzz:  ldx     #0              ; FUZ_LO/HI for Y = 0
        cpy     #0
        beq     :+
        ldx     #2              ; FUZ2_LO/HI for Y = 3
:       lda     CAP_LO
        and     #7
        bne     @hold
        jsr     xorshift        ; a new stick: 0-3 a direction, 4 centred
        and     #7
        cmp     #5
        bcc     :+
        sbc     #4
:       stx     ZP_T1
        tax
        lda     FZ_DIRX,x
        sta     FUZ_CUR,y
        lda     FZ_DIRY,x
        sta     FUZ_CUR+1,y
        ldx     ZP_T1
@hold:  ; fire: down 3 ticks in 8
        jsr     xorshift
        and     #7
        cmp     #3
        lda     #0
        rol     a
        eor     #1
        sta     ZP_T2
.ifdef KEYTEST
        jsr     LS_KEYTEST      ; the key-rules test: its script, no others
        jmp     @nokey
.endif
        ; a key now and then, held 6 ticks, from a table of 8 windows of
        ; 128 ticks (PAUSE comes twice in a row: paused, then not)
        lda     CAP_LO
        and     #$7F
        cmp     #6
        bcs     @nokey
        lda     CAP_LO
        asl     a               ; C = tick bit 7
        lda     CAP_HI
        rol     a
        and     #7
        tax
        lda     FZ_KEYS,x
        cmp     #BK_PAUSE       ; PAUSE: window 3 pauses, window 4 resumes,
        bne     @key            ;   each only if it would (a press the game
        txa                     ;   ignored, in an intro, would leave the
        and     #1              ;   game paused 7 windows of 8)
        ldx     G_PAUSED
        beq     :+
        ldx     #1
:       stx     ZP_T1
        cmp     ZP_T1
        beq     @nokey
        lda     #BK_PAUSE
@key:   asl     a
        asl     a
        asl     a
        ora     #BTN_KEY
        ora     ZP_T2
        sta     ZP_T2
@nokey: lda     ZP_T2
        sta     FUZ_CUR+2,y
@out:   ldx     ZP_T4
        rts
; xorshift16 (7, 9, 8) on FUZ_LO+X / FUZ_HI+X; A = the new high byte
xorshift:
        lda     FUZ_HI,x
        lsr     a
        lda     FUZ_LO,x
        ror     a
        eor     FUZ_HI,x
        sta     FUZ_HI,x
        ror     a
        eor     FUZ_LO,x
        sta     FUZ_LO,x
        eor     FUZ_HI,x
        sta     FUZ_HI,x
        rts
.endproc

        .segment "RODATA"
; down, up, left, right, centred (the game's dead zone is $30-$8F)
FZ_DIRX:        .byte   POT_MID, POT_MID, $10, $D4, POT_MID
FZ_DIRY:        .byte   $D4, $10, POT_MID, POT_MID, POT_MID
; seat, from, to (ticks), buttons. The title: the guest's START (dropped),
; the host's # (dropped: two players stay), the host's * (5 lives), then
; the host's START.
FZ_TAB:
        .byte   1
        .word   100, 106
        .byte   BTN_KEY | (BK_START << 3)
        .byte   0
        .word   150, 156
        .byte   BTN_KEY | (BK_HASH << 3)
        .byte   0
        .word   200, 206
        .byte   BTN_KEY | (BK_STAR << 3)
        .byte   0
        .word   300, 306
        .byte   BTN_KEY | (BK_START << 3)
        .byte   $FF
.ifdef KEYTEST
; the key-rules test (make keys), after the scripted start: seat, from, to,
; buttons. The guest's PAUSE twice (counts), its * and START and # (none
; count), the host's PAUSE twice (counts), the host's * (quits to the
; title), then the host's fire (starts again).
FZ_KT:
        .byte   1
        .word   1000, 1006
        .byte   BTN_KEY | (BK_PAUSE << 3)
        .byte   1
        .word   1200, 1206
        .byte   BTN_KEY | (BK_PAUSE << 3)
        .byte   1
        .word   1400, 1406
        .byte   BTN_KEY | (BK_STAR << 3)
        .byte   1
        .word   1500, 1506
        .byte   BTN_KEY | (BK_START << 3)
        .byte   1
        .word   1600, 1606
        .byte   BTN_KEY | (BK_HASH << 3)
        .byte   1
        .word   1650, 1656
        .byte   BTN_KEY | (BK_RESET << 3)
        .byte   0
        .word   1700, 1706
        .byte   BTN_KEY | (BK_PAUSE << 3)
        .byte   0
        .word   1900, 1906
        .byte   BTN_KEY | (BK_PAUSE << 3)
        .byte   0
        .word   2100, 2106
        .byte   BTN_KEY | (BK_STAR << 3)
        .byte   $FF
.endif
; the key windows, (tick >> 7) & 7: digits (nothing in play), and PAUSE
; twice in a row
FZ_KEYS:
        .byte   $05, $09, $03, BK_PAUSE, BK_PAUSE, $07, $01, $06
        .segment "CODE"
.endif

.ifdef KEYTEST
; LS_KEYTEST -- the key-rules script (FZ_KT) for seat ZP_T3 at tick CAP,
; ORed into ZP_T2. Keeps Y; X is the fuzz stream's (restored by LS_FUZZ).
.proc LS_KEYTEST
        ldx     #0
@e:     lda     FZ_KT,x
        bmi     @out
        cmp     ZP_T3
        bne     @n
        lda     CAP_LO
        cmp     FZ_KT+1,x
        lda     CAP_HI
        sbc     FZ_KT+2,x
        bcc     @n
        lda     CAP_LO
        cmp     FZ_KT+3,x
        lda     CAP_HI
        sbc     FZ_KT+4,x
        bcs     @n
        lda     ZP_T2
        ora     FZ_KT+5,x
        sta     ZP_T2
@n:     txa
        clc
        adc     #6
        tax
        jmp     @e
@out:   rts
.endproc
.endif

.ifdef QUICKGAME
; LS_QUICK -- the full-game rigs: every 64 ticks in a dungeon, player 0's
; bullet "hits" a monster through the game's own test, so dungeons end
; and the Worluk and the Wizard come. Before the VBI (LS_QUICK, from the
; feed): the Worluk or the Wizard, which the VBI tests early on the
; missile-0 collisions (SYN_COLL+0) and the bullet's hit box
; ($0683/$0687/$068B, which its bullet routine rewrites later). After it
; (LS_QUICK_POST, from NET_AFTER): a monster, which main tests on the VBI's
; snapshot $0685. Both consoles run it on the same ticks: deterministic.
.proc LS_QUICK
        jsr     quick_due
        bne     @out
        lda     $BA             ; the Worluk or the Wizard, in slot 0
        beq     @out
        lda     $0606
        cmp     #$FF
        beq     @out
        lda     #1
        sta     SYN_COLL
        ldx     #0
        jmp     quick_box
@out:   rts
.endproc

.proc LS_QUICK_POST
        jsr     quick_due
        bne     @out
        lda     $BA
        bne     @out
        lda     $067F           ; only on the pass that takes the monster
        beq     @out            ;   speed's $10 off again ($067F = 1): a last
                                ;   kill on the other leaves $067D >= 6 while
                                ;   main waits for the slots to free, and
                                ;   DLI#3 then never frees them
        ldx     #0
@s:     txa
        asl     a
        asl     a
        asl     a
        asl     a
        tay
        lda     $0606,y
        beq     @n
        cmp     #$81
        beq     @n
        cmp     #$FF
        beq     @n
        lda     $0605,y
        cmp     #9
        beq     @n
        lda     #1
        sta     $0685
        jmp     quick_box
@n:     inx
        cpx     #6
        bne     @s
@out:   rts
.endproc

; quick_due -- Z set on the cheat's ticks in a dungeon
.proc quick_due
        lda     TICK_LO
        and     #$3F
        cmp     #$10
        bne     @out
        lda     G_HANDLER
        cmp     #<H_PLAY
        bne     @out
        lda     G_HANDLER+1
        cmp     #>H_PLAY
@out:   rts
.endproc

; quick_box -- the bullet's hit box on monster X
.proc quick_box
        lda     #1
        sta     $0683
        lda     $0696,x
        clc
        adc     #3
        sta     $0687
        lda     $0690,x
        clc
        adc     #3
        sta     $068B
        rts
.endproc
.endif

.if ::JITTER
; LS_JITTER -- det B: hold the VBI back after the game's VBI, 0-7 x ~280
; cycles (up to ~2000, within MAIN_PAD: the network's side of a tick is
; bounded by it), a different amount every tick: main still resumes at its
; line, and the dropped frames and the pump move around everything.
.proc LS_JITTER
        lda     JIT_HI
        lsr     a
        lda     JIT_LO
        ror     a
        eor     JIT_HI
        sta     JIT_HI
        ror     a
        eor     JIT_LO
        sta     JIT_LO
        eor     JIT_HI
        sta     JIT_HI
        and     #$07
        tay
        beq     @out
@o:     ldx     #56
@i:     dex
        bne     @i
        dey
        bne     @o
@out:   rts
.endproc
.endif

.if ::STALL_N > 0
; LS_STALL -- det B: drop STALL_N frames in a row once every 64 ticks
; (C set: drop this one).
.proc LS_STALL
        lda     TICK_LO
        and     #$3F
        cmp     #$20
        bne     @clr
        lda     STALL_CNT
        cmp     #STALL_N
        bcs     @no
        inc     STALL_CNT
        sec
        rts
@clr:   lda     #0
        sta     STALL_CNT
@no:    clc
        rts
.endproc
.endif

; ---------------------------------------------------------------------------
; LS_GONE -- the peer is gone (PEER_WHY says how). The sim cannot advance
; without the peer's input, so this never returns: the game's interrupts
; and sound off, our own screen with the opponent's name and the four
; field-diagnostic counters, and a spin until the keypad's RESET. We may be
; inside the game's VBI: the stack starts over.
.proc LS_GONE
        sei
        ldx     #$FF
        txs
        lda     #0
        sta     ANTIC_NMIEN
        lda     #1
        sta     PEER_SCR
        lda     #<BIOS_IVBI
        sta     VVBLKI
        lda     #>BIOS_IVBI
        sta     VVBLKI+1
        jsr     UI_INIT
        lda     PEER_WHY
        beq     @lost
        lda     #<STR_GONE
        ldx     #>STR_GONE
        jmp     @say
@lost:  lda     #<STR_LOST
        ldx     #>STR_LOST
@say:   ldy     #6
        jsr     UI_CENTRE
        lda     #<OPP_NAME
        ldx     #>OPP_NAME
        ldy     #9
        jsr     UI_CENTRE
        lda     #<STR_RESET
        ldx     #>STR_RESET
        ldy     #13
        jsr     UI_CENTRE
        lda     #<STR_DIAG
        ldx     #>STR_DIAG
        ldy     #18
        jsr     UI_CENTRE
        lda     #19
        sta     UI_ROW
        lda     #13
        sta     UI_COL
        lda     DIAG_SLIP
        jsr     UI_HEX2
        lda     #18
        sta     UI_COL
        lda     DIAG_REJ
        jsr     UI_HEX2
        lda     #22
        sta     UI_COL
        lda     DIAG_TMO
        jsr     UI_HEX2
        lda     #26
        sta     UI_COL
        lda     DIAG_ERR
        jsr     UI_HEX2
@spin:  lda     #0              ; no attract-mode dimming while it waits
        sta     B_ATRACT
        lda     SES_KEY
        cmp     #BK_RESET
        bne     @spin
        jmp     NET_COLD
.endproc

; NET_COLD -- the keypad's RESET on our screens: the BIOS's cold start.
.proc NET_COLD
        sei
        lda     #0
        sta     ANTIC_NMIEN
        jmp     ($FFFC)
.endproc
