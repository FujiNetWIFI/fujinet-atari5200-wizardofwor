; vars.inc -- netcode state.
;
; RAM the game never touches (emu/profile.lua, spikes/NOTES.md):
;   $27-$7C      zero page: the game's cold start clears it, so it holds
;                only what the netcode sets again after that (NET_POST)
;   $0300-$05FF  never cleared: the STAT block, the session's result, the
;                rings and queues
;   $0700-$07FF  never cleared: frames, the synthetic registers
;   $272B-$2FFF  never cleared: CRC records, test streams
; Session-only buffers live in the game's bitmap ($3500), free until the
; game starts.
;
; The STAT block sits at a fixed address ($0300) so the Lua rigs can read
; it without a symbol file; keep its order stable and append only.

        .segment "ZEROPAGE"
SYN_CLKLO:      .res 1          ; the sim's RTCLOK: every game read of $02
SYN_CLKHI:      .res 1          ;   and $01 (and its one store) lands here
SYN_POT:        .res 4          ; the stick routine's pots: P0 X/Y, P1 X/Y
HOLD_A8:        .res 1          ; DLI#1's M0PL/M1PL snapshot, kept until the
HOLD_A9:        .res 1          ;   next tick takes it (or not)
NETP:           .res 1          ; $84 for the VBI's two pause tests, or 1 on
                                ;   a dropped frame (display only)
ZP_PTR:         .res 2          ; the netcode's pointer (the gate saves it)

        .segment "STAT"         ; $0300
NET_ACTIVE:     .res 1          ; +00 1 = lockstep armed
NET_ROLE:       .res 1          ; +01 0 = host (seat 0, slot 0), 1 = guest
NET_DROPPED:    .res 1          ; +02 peer gone (either way)
PEER_WHY:       .res 1          ; +03 1 = server said so, 0 = we timed out
PEER_SCR:       .res 1          ; +04 peer-left screen is up
TICK_LO:        .res 1          ; +05 sim tick
TICK_HI:        .res 1          ; +06
DIAG_SLIP:      .res 1          ; +07 stream re-framings
DIAG_REJ:       .res 1          ; +08 refused state chunks
DIAG_TMO:       .res 1          ; +09 mailbox timeouts
DIAG_ERR:       .res 1          ; +0A error replies
RESYNC_HOLD:    .res 1          ; +0B sim frozen for a state push
RS_PEND:        .res 1          ; +0C a resync is wanted
HUD_LEAD:       .res 1          ; +0D slack (remote WM - T) at the last feed
HUD_STL:        .res 1          ; +0E dropped frames (saturating)
HUD_RSY:        .res 1          ; +0F resyncs completed
HUD_HLD:        .res 1          ; +10 hold frames (saturating)
RS_GATE:        .res 1          ; +11 last push: 1 quiet, 2 at the cap
RS_WAITED:      .res 1          ; +12 ticks the last push waited
NET_DELAY:      .res 1          ; +13 d
RMT_WM_LO:      .res 1          ; +14 remote watermark
RMT_WM_HI:      .res 1          ; +15
CRC_LO:         .res 1          ; +16 last checksum
CRC_HI:         .res 1          ; +17
CRC_MIS:        .res 1          ; +18 CRC mismatches seen
NET_MODE:       .res 1          ; +19 0 local, 1 net, 2 solo (test builds)
SES_STATE:      .res 1          ; +1A session progress, for rigs
HUD_POLL:       .res 1          ; +1B transactions / 256 (saturating)
TRACE_LO:       .res 1          ; +1C full-state checksum of the tick just
TRACE_HI:       .res 1          ; +1D   fed (TRACE builds: the det gate)
TRACE_TICK_LO:  .res 1          ; +1E its tick
TRACE_TICK_HI:  .res 1          ; +1F
NET_FRAMES:     .res 2          ; +20 our frame clock (every VBI)
FED_LO:         .res 1          ; +22 last tick fed (both bytes written
FED_HI:         .res 1          ; +23   before TICK moves: the rigs' clock)
SEED_LO:        .res 1          ; +24 START's seed
SEED_HI:        .res 1          ; +25
GATE_N:         .res 1          ; +26 VBIs that tried a tick, mod 256
PARKED:         .res 1          ; +27 the main thread waits in NET_PARK
PUMP_ST:        .res 1          ; +28 the pump's state
TICKED:         .res 1          ; +29 +1 per tick run (NET_PARK watches it)
D3_PEND:        .res 1          ; +2A DLI#3's sim for the last tick is owed
FR_SIM:         .res 1          ; +2B the frame being drawn follows a tick
V_END:          .res 1          ; +2C VCOUNT when the game's VBI body ended
MAIN_LATE:      .res 1          ; +2D main resumed past its line (saturating)
DROP_PARK:      .res 1          ; +2E VBIs dropped: main not parked (sat.)
D3_VBI:         .res 1          ; +2F DLI#3 sims run from the VBI (sat.)
SIM_LATE:       .res 1          ; +30 the VBI's sim start missed its line
PARK_SITE:      .res 2          ; +31 the park site main waits at (tests)
LATE_INFO:      .res 2          ; +33 the last late resume: line wanted, line
                                ;   it was (VCOUNT)

        .segment "PVARS"        ; $0340: never cleared
PUMP_BUSY:      .res 1          ; the pump is mid-step (the gate defers)
RNG_LO:         .res 1          ; the sim's stand-in for POKEY RANDOM
RNG_HI:         .res 1
RNDVAL:         .res 1
MB_SEQ:         .res 1          ; the transaction in flight
OPP_NAME:       .res 9          ; (the opponent-gone screen needs it)
PRB_MIN:        .res 1          ; the session's probe of the cart: a STATUS
PRB_AVG:        .res 1          ;   timed with the console spinning, in
PRB_MAX:        .res 1          ;   VCOUNT steps (2 scanlines), of 16
KEY_LATCH:      .res 1          ; NET_KEY: the last keypad code, $FF none
D3_RUN:         .res 1          ; the VBI is running DLI#3's sim
CAP_KEYS:       .res 1          ; (spare)
SYN_TRIG:       .res 2          ; TRIG0-1 for the play VBI's fire tests
SYN_TTRIG:      .res 2          ; TRIG0-1 for the title/high-score screens
SYN_COLL:       .res 16         ; $C000-$C00F as the frame after a tick left
                                ;   them (COLL_CAPTURE)
A8_NEW:         .res 1          ; DLI#1 filled HOLD_A8/A9 in a sim frame
COLL_ACC:       .res 16         ; the collisions of the frames drawn after a
                                ;   tick since the game's last HITCLR
WAIT_LINE:      .res 1          ; NET_PARK: VCOUNT main resumes at
ZP_SAVEV:       .res 1          ; (spare)
REBASE_REQ:     .res 1          ; the gate asks main to rebase (resync)
PK_SP:          .res 1          ; NET_PARK: main's stack pointer there and
PK_A:           .res 1          ;   its registers -- a resync carries these
PK_X:           .res 1          ;   four, in this order (image.inc: CTX)
PK_Y:           .res 1
PK_T:           .res 1          ; TICKED when main parked
CTX_BUF:        .res 4          ; guest: the host's PK_SP..PK_Y, received
LATE_T:         .res 1          ; NET_PARK's line

        .segment "RT"           ; $0400-$05FF: never cleared
LOC_RING:       .res RING_N*REC_LEN     ; our input by (tick & 31) * 3
RMT_RING:       .res RING_N*REC_LEN     ; the peer's
RXACC:          .res 64         ; inbound byte stream, circular (& $3F)
TXQ:            .res 64         ; outbound byte stream, circular (& $3F)
CAP_DONE:       .res 1          ; this tick's input is captured and queued
POST_PEND:      .res 1          ; the gate owes the last tick its epilogue
CK_NEXT:        .res 1          ; next CRC part due (CK_DONE = complete)
CAP_LO:         .res 1          ; the tick being captured (T + d)
CAP_HI:         .res 1
LS_WAIT0:       .res 2          ; NET_FRAMES when the gate started waiting
RX_WR:          .res 1          ; RXACC: the pump writes, parses, reads
RX_RD:          .res 1
TXQ_WR:         .res 1          ; TXQ: the gate writes, the pump reads
TXQ_RD:         .res 1
PUMP_N:         .res 1          ; bytes in the WRITE in flight
PUMP_T0:        .res 2          ; NET_FRAMES at launch
NAVAIL_LO:      .res 1
NAVAIL_HI:      .res 1
NGOT:           .res 1
NREQ:           .res 1
MB_OK:          .res 1
MB_ERR:         .res 1
MB_TMO_LO:      .res 1
MB_TMO_HI:      .res 1
MB_T0:          .res 1
MB_ABORT:       .res 1          ; session: * cancels a transaction
RS_R_LO:        .res 1
RS_R_HI:        .res 1
RS_POS_LO:      .res 1
RS_POS_HI:      .res 1
RS_N:           .res 1
RS_PTMO:        .res 1
RS_TO_LO:       .res 1
RS_TO_HI:       .res 1
RS_PUSHING:     .res 1          ; host: a push is streaming (RS_PUSH_STEP)
RS_ENDP:        .res 1          ; guest: END arrived; main rebases
RS_ASK:         .res 1          ; guest: a mismatch; the gate asks once
HOLD_ACK:       .res 1          ; guest: the gate is holding, chunks may land
CK_REG:         .res 1          ; the CRC fold's place: IMG_TBL offset,
CK_OFF:         .res 2          ;   and 16 bits into that region
PEER_CK:        .res 4          ; the peer's last CRC: tick lo/hi, crc lo/hi
ZP_T1:          .res 1          ; scratch
ZP_T2:          .res 1
ZP_T3:          .res 1
ZP_T4:          .res 1
ZPSAVE:         .res 2          ; the gate keeps ZP_PTR for what it interrupts
GSAVE:          .res 4          ; and ZP_T1..T4
PT1:            .res 1          ; the pump's own scratch
PT2:            .res 1
PSKIP:          .res 1          ; bytes still to drain of an unwanted frame
PSAVE:          .res 6          ; the pump borrows ZP_T1..T4 and ZP_PTR
PEER_CK_NEW:    .res 1          ; PEER_CK holds a CRC the gate has not seen
FOLD_N:         .res 2          ; IMG_FOLD's budget
TXQ_PW:         .res 1          ; TXQ: staged write index (the gate's)
TXQ_SX:         .res 1
; telemetry, per report window (TM_SEND): the gate's lead, the pump's
; transactions, the last PING's round trip
; (TM_LMIN..TM_SMAX go out in this order: keep it)
TM_LMIN:        .res 1          ; least and most RMT_WM - T at the gate
TM_LMAX:        .res 1          ;   (signed: -1 is a wait)
TM_RTT:         .res 1          ; frames from PING to PONG, the last one
TM_TX:          .res 1          ; transactions finished
TM_FAST:        .res 1          ;   of them, done by the next pump step
TM_SMAX:        .res 1          ; the most steps one took
PUMP_PN:        .res 1          ; steps the one in flight has taken
PING_T0:        .res 1          ; NET_FRAMES (low) when the PING was queued
PING_OUT:       .res 1          ; a PING is out
CRC_SEND:       .res 1          ; a CRC record waits for room on the wire
CRC_TK_LO:      .res 1          ;   for this tick
CRC_TK_HI:      .res 1
TM_DUE:         .res 1          ; a telemetry report is due

        .segment "TAILA"        ; $0700
FRMBUF:         .res 36         ; one extracted frame: [len][type][payload]
SEATREC:        .res 6          ; the tick's records: seat 0, seat 1
OWN_CRC:        .res 32         ; 8 records: tick_lo tick_hi crc_lo crc_hi
FUZ_LO:         .res 1          ; test builds: per-console input fuzz
FUZ_HI:         .res 1
FUZ2_LO:        .res 1          ; SOLO builds: the other seat's fuzz
FUZ2_HI:        .res 1
FUZ_CUR:        .res 6          ; current fuzz records, [0] ours, [3] seat 2
JIT_LO:         .res 1          ; det B: jitter stream
JIT_HI:         .res 1
STALL_CNT:      .res 1

        .segment "TAILB"        ; $272B: spare for now

        .segment "STKBUF"       ; $2800: guest, a resync's stack page

STK_BUF:        .res 256        ;   (the host's, received; RS_REBASE)

        .segment "SES"          ; $3500: session only (the game clears it)
UI_SCR:         .res 960        ; our text screen (40 x 24)
LOBBY_CACHE:    .res 73         ; count, then 8 x (name[8] status)
LOBBY_CNT:      .res 1
MENU_SEL:       .res 1
MENU_PREV:      .res 1
SES_TMR:        .res 2
SES_KEY:        .res 1          ; last keypad code (session), $FF none
SES_TRY:        .res 1
KEY_LAST_LO:    .res 1
NAME_BUF:       .res 9
NAME_LEN:       .res 1
UI_ROW:         .res 1
UI_COL:         .res 1
UI_PTRSAVE:     .res 2
TXBUF:          .res 80         ; the session's outbound frame
SRV_BUF_LEN = 80
SRV_BUF:        .res SRV_BUF_LEN ; the devicespec NET_OPEN uses
SRV_LOBBY:      .res 1          ; 1 = it came from the Lobby's appkey
SRXACC:         .res 128        ; the session's inbound stream (& $7F)
SFRM:           .res 80         ; one extracted frame (LOBBY: up to 75)
SRX_WR:         .res 1
SRX_RD:         .res 1
PRB_SUM:        .res 2          ; SES_PROBE's total and count
PRB_CNT:        .res 1
