# spikes/NOTES.md -- measurements behind the design

Raw numbers from M0 (`make mirror`, `make profile`) and the rigs. PORTING.md says
what was decided from them.

## The cartridge

- 16K one-chip: `file[0]` at `$8000`, the same 16K answering at `$4000`. `$BFFD = $FF`
  (no BIOS title), start `$82F2`. MAME's softlist: `wow`, slot `a5200_rom`.
- Traced code (`tools/m6502dis.py`, recursive descent from the reset vector, the RAM
  vector table at `$82E6`, the per-mode VBI handlers `$85A4`/`$850E`/`$8EA8` and the DLIs
  `$84C3`/`$9BD3`): `$82B1-$82E5`, `$82F2-$A016`, `$A01D-$B473`; 5,989 instructions.
  `$A017-$A01C` is dead (a `bmi`/`bpl` pair always branches over it). Everything else
  is data.
- In the mailbox arena `$B000-$B7FF`: the tail of the stick routine `$AFC6` (it runs
  across `$B000`), code to `$B473`, then title tables, the copyright, the RLE charset
  stream `$B524-$B766` and its value table `$B4FC`, the message strings and their
  pointer table `$B78C`, the high-score heading `$B7AF` (ANTIC fetches it: display list
  `$828C`, LMS high byte at `$8291`), tune tables, and nine 20-byte text records at
  `$B7E1` that run past `$B800`.
- At the claim `$BFE0-$BFE7`: records 1-3 of an 8-record pointer table at `$BFDB`
  (records 0-3 read only at `$B2BA`, inside the moved code; 4-7 at `$AE9B..`).
- Relocation: `$AFC6-$B894` -> `$6FC6`, `$BFDB-$BFEA` -> `$7FDB` (their stock mirror
  addresses). 69 bytes: 51 operands outside, 1 `JSR $AFC6`, the immediate `#$B5` at
  `$832D`, the LMS at `$8291`, 7 operands inside the block, 7 pointer-table high bytes,
  the `$BFDB` operand. 17 immediates in `$AF-$B8`/`$BF` that are not addresses are
  listed in `relocmap.NOT_ADDR`.
- `make mirror`: the relocated 16K against the original in MAME's own slot, fuzzed
  inputs with a hit cheat (dungeons 1-5, the Worluk, the Wizard): 30,000 frames, RAM
  equal every 8 frames (3 pointer cells hold `$7x` for `$Bx`: `$01F3`, `$01F7`, `$06F3`),
  0 reads of the arena or the claim. 555 of the moved block's 588 instructions ran.
- One store into ROM: `$937C INC $9380` (a leftover; its flags are dead). Now `BIT`.

## The frame (`make profile`, 108,000 frames, fuzzed, stock)

VCOUNT is scanline / 2 (0-130 on NTSC).

| Event | VCOUNT |
|---|---|
| The game's VBI handler enters (`$8EA8`) | 126, always |
| The play VBI ends (HITCLR at `$948A`) | 128-130, or 0-29 the next frame |
| Main reaches its wait (`$A093`) in a dungeon | 129-130 or 0-29: right after the VBI |
| DLI#1 (`$80 = 0`: cage icons, M0PL/M1PL -> `$A8/$A9`) | 76 (scanline 152, the maze's last line) |
| DLI#2 (`CHBASE $0C`) | 84 |
| DLI#3 (radar multiplex; one monster's AI and draw) | 85 |

- The dungeon's display list `$2110`: 24 blank lines, 61 mode-D lines from `$3500`
  (scanlines 32-153), mode 4 and mode 7 lines below with the three DLIs.
- In a dungeon, main finished its pass before DLI#3 in every frame it ran one
  (66,858 of 66,858); 22,411 frames main waited elsewhere (deaths, the Worluk and
  Wizard loops, the jingle waits).
- Stack low-water mark `$01EA` (DLI#3, under main).

## Where main waits (the VBI's interrupted PC, 108,000 + 108,000 frames)

Main spends most of a dungeon frame in `$A093-$A097` (the main loop's RTCLOK wait),
and otherwise in the loops listed in `tools/patches.py` PARK: the title (`$845A`,
`$847E`), the jingle waits (`$8615`, `$8623`, `$A0C9`, `$A3E6`, `$A3F7`, `$A518`), the
pause loop (`$A7E6`), the high-score screen (`$88DD`), game over (`$A0BA`), the
Worluk (`$AA67`, `$AAC5`, `$AAEA`), the Wizard (`$A88D`, `$A8C5`, `$A911`), a slot to
free (`$A394`), the escape and bonus waits (`$A98C`, `$A9CA`, `$A9F5`, `$AA23`,
`$AB38`, `$AB51`, `$AB66`), level changes (`$A4FC`, `$A898`, `$A41F`).

## Determinism (`make det`)

- A vs B (9 dropped frames every 64 ticks, up to ~2,000 cycles of jitter after every
  tick's VBI): 12,000 ticks, every whole-state checksum equal; dungeon 2, the Worluk,
  the Wizard, a game over, 13 pauses. Main resumed late 0 times, the VBI's sim start
  0 times.
- Found by it:
  - the collision copy changing under main and the CRC fold (ticks = 17 mod 64);
    fixed by latching at the VBI and publishing at the tick;
  - main resuming late (jitter past MAIN_PAD) changed a P0PF bit for a frame: main's
    resume line is part of the sim's input. MAIN_PAD 12 -> 16 counts.
- det-neg: the BIOS's RTCLOK in place of the sim's diverges at tick 2; sim work with
  main not parked diverges at tick 0.
- Stalls alone (no jitter) found the third collision bug: M0PL differed at a stall
  tick, from frames piled up while the game skipped its HITCLR. Fixed by the
  accumulator (PORTING §3).
- 30,000 ticks (dungeon 5, the Worluk, the Wizard, 3 game overs, the high scores, 29
  pauses): one transient tick, M0PL bit 2 (a bullet leaving its own Worrior, which P2
  doubles), the first frame it shows; the game never reads that bit. The collision
  copy left the CRC.
- Then 3 ticks of `$0686` (the VBI's M1PF snapshot) at 16216: a DLI entering at a
  different cycle depending on which pump instruction it interrupted. Parked main now
  waits out VCOUNT 62-88 on WSYNC. 30,000 ticks: 0 differ.

## The internet (`make wan`, netem 25 ± 4 ms each way on the relay's port, 180 s)

| fujinet-pc | d | ticks/s | dropped frames/min |
|---|---|---|---|
| fujinet-firmware #2568 (worktree ~/Workspace/fn-wow-pcnd) | 10 | 59.88 | 0.5 |
| before #2568 | 15 | 59.82 | 2.8 |

## The rig (two MAMEs, two fujinet-pc, the relay, d = 10, LAN)

- 90 s: 76 CRC pairs, 0 mismatches, SIM hashes equal, 59.8 ticks/s, 0-4.5 dropped
  frames/min, main never late, the VBI's start never late, 0 guard hits.
- The first try had mailbox errors and stream slips: the VBI's netcode clobbered the
  scratch the pump in main was using. NET_DVBI now saves it.
- The session hung at the lobby: with `$BFFD = $FF` the BIOS jumps to the cart with no
  RAM vectors (VVBLKI was `$0000`: RTCLOK stood still). NET_BOOT installs them.
