; image.inc -- what the CRC covers and what a resync replaces.
;
; The sim's state is what the game's sim work writes (emu/profile.lua's
; write map, spikes/NOTES.md): its zero page (but $80, the DLIs' counter),
; the monster slots and variables $0600-$06FF (but $06BC-$06BF, DLI#1's
; snapshots nothing reads), the scores and the high-score table
; $0E00-$0EDB, the score line $3F00-$3F77; and ours that the sim reads: the
; clock and the RANDOM stand-in. The CRC covers those (CK_TOTAL bytes). Not
; the collision copies: they are an input drawn from the picture, and a
; bit the game never uses can differ for a frame (a bullet leaving its own
; Worrior); whatever one does change lands in the cells above. A resync
; also carries them, the bitmap and the players and
; missiles (the game draws into them and never redraws all of it), the
; display's shadows, and the host's parked main thread: its stack page and
; registers, which the guest takes at the rebase (resync.s).
; Never the netcode's cells, the shadows, nor the DLIs' or the display's.

        .segment "RODATA"
; IMG_TBL: address, count (16 bits); a count of 0 ends it. The image is the
; regions end to end; a STATE chunk never crosses one.
IMG_TBL:
        .word   $0019, 1        ; the key
        .word   $0020, 7        ; the mode's VBI, CHBASE, stick temps, debounce
        .word   $007D, 1        ; main's frame latch
        .word   $0081, $7F      ; the game's state, $81-$FF
        .word   SYN_CLKLO, 2
        .word   $0600, $BC      ; monster slots, variables
        .word   $06C0, $40
        .word   $0E00, $DC      ; scores, the blink line, high scores
        .word   $3F00, $78      ; the score line
        .word   RNG_LO, 3       ; RNG_LO, RNG_HI, RNDVAL
IMG_CK_END:
        .word   SYN_COLL, 16    ; (an input: what it changes is in the CRC)
        .word   HOLD_A8, 2      ; (zero page, after the CRC part)
        .word   A8_NEW, 1
        .word   D3_PEND, 1
        .word   COLL_ACC, 16    ; the game's collisions so far
        .word   $0005, 12       ; the display list, DMA, colours (shadows)
        .word   $0206, 2        ; the DLIs' vector
        .word   $0980, $0280    ; missiles and players
        .word   $3500, $0A00    ; the bitmap and the status lines
IMG_STK:
        .word   $0100, $0100    ; the host's parked main: its stack page and
IMG_CTX:
        .word   PK_SP, 4        ;   PK_SP, A, X, Y (the guest stages both)
        .word   0, 0
        .segment "CODE"
CK_TOTAL        = 1 + 7 + 1 + $7F + 2 + $BC + $40 + $DC + $78 + 3
CK_STEP         = (CK_TOTAL + CK_SLICES - 1) / CK_SLICES
RS_CHUNK        = 24            ; data bytes per STATE frame (len = n + 3)
