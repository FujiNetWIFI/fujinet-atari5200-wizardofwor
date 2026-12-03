# PORTING.md — what this port measured, decided and learned

This is the third Atari 5200 member of the FujiNet netplay family. It assumes the first two ports' notes and doesn't repeat them:
- `fujinet-atari5200-realsports-football/PORTING.md` (the mailbox rules, the pots rule, the Lobby's limits, the rig);
- `fujinet-atari5200-ballblazer/PORTING.md` (the non-blocking pump, telemetry, the CRC fold, moving code out of the arena).

What follows is only what was new here. The raw measurements are in `spikes/NOTES.md`.

## 1. A 16K cart whose code sits in the arena

- **The image is a flat 32K.** Wizard of Wor is a 16K one-chip cart at `$8000-$BFFF`, mirrored at `$4000`. In a ROM-kind image the game stays at `$8000` and the low half is free.
- **The arena and the claim are game bytes.** `$B000-$B7FF` holds code and data, and `$BFE0-$BFE7` is in the middle of a pointer table.
- **They move to their mirror addresses.** `$AFC6-$B894` goes to `$6FC6` and `$BFDB-$BFEA` to `$7FDB`: exactly where the stock cart already answers with the same bytes. Only high bytes change (`$Bx` → `$7x`), so no page crossing moves and no cycle count changes.
  - 69 bytes in all (`tools/relocmap.py`), found by a recursive-descent trace of the whole ROM.
  - The traps:
    - a display list in ROM whose LMS points into the block (ANTIC fetches it on the high-score screen);
    - an immediate pair that builds a pointer to the charset's RLE stream;
    - a routine that runs across `$B000`;
    - a text table that runs past `$B7FF`.
  - 17 immediates look like high bytes of the block but aren't (`relocmap.NOT_ADDR`); a byte-pattern patcher would break them.
- **The relocated 16K proves itself.** With the 69 bytes changed, the 16K still runs on stock mapping, through the mirror. `make mirror` plays it against the original with the same inputs: the same RAM every 8 frames over 30,000 frames, and no read of the arena or the claim.
- **One store into ROM:** `$937C INC $9380`, a leftover with dead flags. It is a `BIT` now, so the cart's bus never sees a write cycle.

## 2. The sim runs in three places

Wizard of Wor splits its work three ways:
- the VBI moves the players and bullets, runs the cages, scoring, deaths and the jingle that the main thread waits on;
- DLI#3 moves one monster a frame, with RANDOM;
- the main thread runs at most one pass a frame and waits between passes on RTCLOK, the key debounce, the jingle step or a draw latch.

They share cells with no protection: the main loop does a read-modify-write on `$067D` while DLI#3 increments it. Two consoles whose timing differs would interleave them differently.

- **One sequence for everyone.** The interrupts do sim work only while main is parked in one of its waits. Each wait is patched to call `NET_PARK`, exactly once per pass of its loop: 32 sites (`tools/patches.py` PARK). Then the sim is VBI(T), main up to its next wait, DLI#3(T), VBI(T+1), and so on on every console.
  - When main isn't parked, the VBI drops the frame and only keeps the display going.
  - When DLI#3 finds main busy, its monster is owed and runs from the next VBI.
- **Finding the waits.** The profile records where main is when the VBI fires; the static scan lists every loop that reads something the interrupts write. A missed wait shows as a hang, not a desync: no tick can come while main spins outside `NET_PARK`.
- **Most waits call the in-game keypad check `$87D4` once a pass,** so retargeting that JSR to a park wrapper is a 2-byte patch. Loops that call it only on some passes (the Worluk's, the Wizard's) park at their top instead.
- **Dropped frames take the game's own display tail.** The play VBI ends in a part that sets colours and P/M positions and stops early when paused (`$9339`). Two `lda $84` become `lda NETP`, which is `$84` on a tick and 1 on a dropped frame.

## 3. The collisions are inputs, so timing is too

The game reads the collision registers in the VBI, in DLI#1 and in the main thread, and those registers come from what was drawn.

- **The game's copy changes only at a tick.** Every VBI latches the 16 registers if the frame just drawn followed a tick (a dropped frame's drawing never counts), and the next tick publishes the latch to `SYN_COLL`, which the game's 23 reads use. `make det` found the first version wrong: the latch went straight into the game's copy, and main and the CRC fold saw it change under them.
- **DLI#1's snapshot (player shoots player) waits for the tick too:** `HOLD_A8/A9`.
- **The beam position is part of the input.** Main draws into the bitmap while the screen is being scanned. If main runs a few lines later on one console, a sprite can overlap a different set of pixels, and a collision bit differs.
  - The VBI starts the game's VBI on a fixed line (`V_SIM`, VCOUNT 4), with the network-dependent work moved after it.
  - `NET_PARK` lets main go on a fixed number of lines after the game's VBI ended (`MAIN_PAD`, 16 counts).
  - `det` B's jitter showed it: with main resuming past its line, a P0PF bit differed for one frame. `MAIN_LATE` and `SIM_LATE` count misses; every gate wants them at 0.
- **Main's scratch.** The pump now runs in main's park (main is idle most of the frame), and the VBI's netcode interrupts it. The first rig had mailbox errors and stream slips until `NET_DVBI` saved the scratch it shares with the pump.

## 4. Synthetic registers

- **RTCLOK** is game logic: 51 reads and a store. They read `SYN_CLKLO/HI`, which only a tick advances; the BIOS's clock runs on for its own use.
- **Pots:** the stick routine's two `LDA $11,X` read `SYN_POT` (zero page `$27-$7C` is free, so every operand patch stays the same size).
- **Triggers:** in play `SYN_TRIG`; on the title and the high-score screen `SYN_TTRIG`, which in a match carries only the host's fire.
- **The keypad:** VKYBDF latches the code; the tick writes `$19`, `$26` and `$04` as the game's handler did. The game's own debounce runs on the fed value.
- **CONSOL:** the stock keypad scan alternates between the two controllers every frame. In a match each player's keypad is controller 1, so the scan stays there.
- **RANDOM:** 9 reads at 8 sites, three of them in DLI#3, in four forms (LDA, AND, LDY, ADC). One wrapper each.

## 5. Resync carries main

The host's push used to be "the sim's RAM". Here the main thread can be parked at any of 32 sites with its own return addresses on the stack, so RAM alone isn't the state.
- The image also carries the host's parked main thread: its stack page and `PK_SP`, `A`, `X`, `Y` from `NET_PARK`.
- The guest receives those into a staging buffer. At the rebase it switches to a scratch stack, rewrites the stack page above the host's SP, takes the host's SP and registers, and parks again where the host was. Its own old frames are never returned through.
- The push starts from the gate, where main is always parked. `make m4` shows the guest coming back in step after a poked desync.

## 6. Bugs this port hit

- **The BIOS's vectors.** With `$BFFD = $FF` the BIOS jumps to the cart with no RAM vectors (the game installs its own table). The session's clock stood still until `NET_BOOT` installed the BIOS's.
- **The collision copy moving under main and the CRC.** See §3.
- **The VBI clobbering the pump's scratch.** See §3.
- **The push never started.** It waited for main to be parked in the network's post-tick work, which only runs with main awake. It now starts from the gate.
- **A test cheat's timing.** The full-game builds kill a monster every 64 ticks through the game's own hit test. The bullet routine rewrites the hit box every VBI, so the monster cheat pokes it after the VBI; the Worluk and the Wizard are tested early in the VBI, so theirs goes before it.

## 7. Numbers

| What | Value |
|---|---|
| Tick | one VBI's sim work, 60 a second |
| Delay | d = 10 by default; the relay's `--delay` sets it, the ROM accepts 1-15 |
| CRC | every 64 ticks over 749 bytes, folded over 32 parks in main's idle time |
| Resync image | about 4.2K: the CRC's part, the display shadows, the players and missiles, the bitmap, and the host's stack page and registers; 24-byte chunks |
| Netcode | about 7.5K in `$4000-$6FC5` and `$7895-$7FDA` |
| Patches | 128 sites plus the 69 relocated bytes, all the same size as what they replace |
| Stack | `$01DD` at the deepest (rig, cart guard) |
