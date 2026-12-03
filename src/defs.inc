; defs.inc -- equates shared by every netcode module.
;
; Three address spaces meet here: the 5200 hardware and BIOS, the FujiNet
; cartridge mailbox at $B000 (mirrored from fujinet-firmware
; pico/atari-5200/firmware/include/fuji_mailbox.h), and the game's own RAM
; and code (measured, not assumed: emu/profile.lua, spikes/NOTES.md).

; ---------------------------------------------------------------- hardware
GTIA_M0PF       = $C000         ; read: collisions, $C000-$C00F
GTIA_M0PL       = $C008         ; read: M0PL, M1PL $C009
GTIA_GRAFP0     = $C00D         ; GRAFP0-3 $C00D-$C010, GRAFM $C011
GTIA_TRIG0      = $C010         ; read: 0 = pressed (TRIG0-3 $C010-$C013)
GTIA_PRIOR      = $C01B
GTIA_GRACTL     = $C01D
GTIA_HITCLR     = $C01E
GTIA_CONSOL     = $C01F         ; bit 2 pots on, bits 0-1 keypad select
ANTIC_DMACTL    = $D400
ANTIC_CHBASE    = $D409
ANTIC_WSYNC     = $D40A
ANTIC_VCOUNT    = $D40B
ANTIC_NMIEN     = $D40E
POKEY_POT0      = $E800         ; read: POT0-7 $E800-$E807
POKEY_AUDF1     = $E800         ; write: AUDF1/AUDC1 .. AUDF4/AUDC4
POKEY_AUDCTL    = $E808
POKEY_KBCODE    = $E809
POKEY_IRQEN     = $E80E         ; write
POKEY_IRQST     = $E80E         ; read: bit 7 BREAK (top button), bit 6 key;
                                ;   0 = it happened
POKEY_SKCTL     = $E80F

; ---------------------------------------------------------------- BIOS
B_POKMSK        = $00
B_RTCLOKH       = $01           ; RTCLOK: $02 is the low byte, +1 per VBI
B_RTCLOKL       = $02           ;   (BIOS VBI only: the game reuses both)
B_CRITIC        = $03
B_ATRACT        = $04
B_SDLSTL        = $05           ; display list shadow
B_SDLSTH        = $06
B_SDMCTL        = $07
B_PCOLR0        = $08
B_COLOR1        = $0D           ; mode 2: character luminance
B_COLOR2        = $0E           ; mode 2: background
B_COLOR4        = $10           ; border
B_PADDL0        = $11           ; $11-$18: the BIOS VBI's copies of POT0-7
VVBLKI          = $0202
VVBLKD          = $0204
VDSLST          = $0206
VKYBDI          = $0208
VKYBDF          = $020A
VTRIGR          = $020C
VBRKOP          = $020E
BIOS_XITVBL     = $FCB2         ; pla tay pla tax pla rti (also the keypad exit)
BIOS_IVBI       = $FCB8         ; the BIOS's immediate VBI (the game keeps it)
BIOS_IRQ        = $FC03         ; the BIOS's IRQ dispatch
BIOS_KEYI       = $FD02         ; the BIOS's keypad decoder (then VKYBDF)
BIOS_FONT       = $F8           ; CHBASE page of the BIOS font

; ---------------------------------------------------------------- mailbox
; Console -> cart is reads only: lda FN_RSEL+n selects register n, lda
; FN_RDAT+v writes v to it, lda FN_TX+b appends byte b. Only mailbox.s may
; touch $B500-$B7FF (tools/checkrom.py), always lda abs or abs,X/Y from a
; page-aligned base, never twice in a row at one address.
FN_RPLY         = $B000         ; 1K reply window
FN_ACKS         = $B400         ; echoes SEQ when the reply is ready
FN_STATUS       = $B401         ; bit 0: the ESP32 link is up
FN_ERR          = $B402
FN_RCMD         = $B403         ; $06 ACK / $15 NAK
FN_RXLO         = $B404
FN_RXHI         = $B405
FN_MAG0         = $B409         ; 'F'
FN_MAG1         = $B40A         ; 'N'
FN_RSEL         = $B500
FN_RDAT         = $B600
FN_TX           = $B700
FR_DEV          = $00
FR_CMD          = $01
FR_NPAR         = $02
FR_DRST         = $05
FR_SEQ          = $10

FNDEV_FUJI      = $70
FNDEV_N1        = $71
NETCMD_OPEN     = $4F
NETCMD_CLOSE    = $43
NETCMD_READ     = $52
NETCMD_WRITE    = $57
NETCMD_STATUS   = $53
OPEN_MODE_RW    = 12
CMD_OPEN_APPKEY = $DC
CMD_CLOSE_APPKEY = $DB
CMD_READ_APPKEY = $DD

; Mailbox wait budgets, in frames. The cart gives up on most commands after
; 5 s and on network OPEN/CLOSE after 90 s, and always echoes ACKSEQ.
MB_TMO_FAST     = 6*60
MB_TMO_OPEN     = 40*60         ; a connect that has not happened by now
                                ;   will not; the session falls back
PUMP_TMO        = 6*60          ; the in-game pump: frames per transaction

; ---------------------------------------------------------------- wire
; Frame type ids -- must match server/c (protocol v1, the INTV/NES family).
FT_HELLO        = $01
FT_LIST         = $02
FT_LOBBY        = $03
FT_JOIN         = $04
FT_START        = $05
FT_INPUT        = $06
FT_CRC          = $07
FT_STATE        = $08
FT_RESYNC       = $09
FT_BYE          = $0A
FT_PEER_LEFT    = $0B
FT_PING         = $0C
FT_PONG         = $0D
TM_MAGIC        = $B1           ; a PING carrying telemetry: [B1][16 bytes]
TM_LEN          = 17            ;   (any relay answers a PING with a PONG;
                                ;   wow-relay also logs this one)
PROTO_VER       = 1

; An input record, in the rings and on the wire (INPUT payload after the
; tick): pot X, pot Y, buttons. Buttons: bit 0 the bottom button, bit 2 a
; keypad interrupt came in the tick, bits 3-6 its code (the BIOS's: 0-9,
; $0A *, $0B #, $0C START, $0D PAUSE, $0E RESET). The top button is unused.
REC_LEN         = 3
RING_N          = 32            ; ticks; holds T..T+2d, so d <= 15
BTN_TRIG        = $01
BTN_TOP         = $02
BTN_KEY         = $04
POT_MID         = $72

; ---------------------------------------------------------------- the game
; Wizard of Wor splits its work three ways (emu/profile.lua):
;   the deferred VBI: the root $82CD (CHBASE, the key debounce $26, CONSOL),
;     then JMP ($0020), the handler of the mode: $8EA8 play (players,
;     bullets, cages, scoring, the jingle the main thread waits on), $850E
;     the title and high scores, $85A4 nothing
;   DLI#3 ($9BD3 with $80 >= 2, play only): one monster's AI and draw a frame
;     ($9C84 on; $9C45-$9C83 is display: colours, the radar's multiplex)
;   the main thread: one pass per frame at most, waiting on RTCLOK, $26, the
;     jingle step $E4 or the draw latch $067C between passes
; The netcode makes that one sequence (hooks.s): VBI(T), main to its next
; wait, DLI#3(T), VBI(T+1)... by running the interrupts' sim work only
; while the main thread is parked in one of its waits (NET_PARK).
G_COLD          = $82F2         ; reset code: clears RAM, then the title
G_ROOTVBI       = $82CD         ; the game's VVBLKD
G_HANDLER       = $20           ; the mode's VBI handler: JMP ($0020)
H_PLAY          = $8EA8
H_TITLE         = $850E
G_DISPTAIL      = $9339         ; the play VBI's last part: colours, P/M
                                ;   positions, PMBASE, then (unless paused)
                                ;   the doors and the enemy bullets
G_D3ENTRY       = $9C84         ; DLI#3 past its display work (NET_D3)
G_D3SIM         = $9C88         ; DLI#3's sim part, after ldx #$50 / ldy #5
G_DLIX          = $9CFB         ; the gameplay DLI's exit: pla tay pla tax
                                ;   pla rti
G_GRAPHGEN      = $8C54         ; boot: the generated graphics (after the
                                ;   RAM clear and the vectors)
G_KEYCHK        = $87D4         ; in-game keypad check (and game over)
G_HSCHK         = $8960         ; the high-score screen's keys and fire
G_KEY           = $19           ; the key the keypad interrupt left; $FF none
G_KEYDB         = $26           ; key debounce: frames before $19 counts
G_CHBASE        = $22           ; CHBASE shadow
G_DLICNT        = $80           ; which DLI comes next
G_LIVES         = $81           ; 3, 5 or 7 (the title's *)
G_PLAYERS       = $82           ; 0 one player, 1 two (the title's #)
G_OVER          = $83           ; game over
G_PAUSED        = $84
G_MODE6DA       = $06DA         ; 1 title, 2 high scores, 4 intro, 0 play
G_NODLI         = $06F8         ; nonzero: the DLIs do nothing
G_A8            = $A8           ; DLI#1's M0PL/M1PL snapshot (the VBI reads
G_A9            = $A9           ;   it: player shoots player)
DL_PLAY         = $2110         ; the dungeon's display list (3 DLIs)

; the BIOS keypad handler's codes (A at VKYBDF)
BK_STAR         = $0A
BK_HASH         = $0B
BK_START        = $0C
BK_PAUSE        = $0D
BK_RESET        = $0E

; ---------------------------------------------------------------- zero page
; The game never touches $27-$7C (static and profiled). Its cold start
; clears all of zero page, so these hold nothing that must outlive it.
