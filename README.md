# Wizard of Wor (Atari 5200) — FujiNet Netplay

Two-player Wizard of Wor (CBS Electronics, 1983) over the network. Each player sits at their own Atari 5200 with a FujiNet cartridge and runs one Worrior in the same dungeon: co-operate, or shoot each other for the points, as on one console. A small relay on fujinet.online matches the players by name and is listed in the FujiNet Lobby.

| The lobby: waiting for an opponent | Matched |
|---|---|
| ![Lobby](docs/screenshots/lobby.png) | ![Matched](docs/screenshots/matched.png) |

*Two consoles, one game, at the same tick: the host (left) and the guest (right). The sim is identical; each console draws its own frames.*

| Host, tick 3000 | Guest, tick 3000 |
|---|---|
| ![Host](docs/screenshots/host-tick3000.png) | ![Guest](docs/screenshots/guest-tick3000.png) |

![The opponent walked out](docs/screenshots/opponent-left.png)

## Playing

1. Boot the game:
   - from the FujiNet Lobby: pick **Wizard of Wor**, then the server, or
   - from CONFIG: `TNFS://apps.irata.online/ATARI-5200/FUJINET/WizardOfWor.a52`.
2. The game connects and lists the players who are waiting.
   - **Fire** (or **#**) challenges the one under the cursor; the stick moves it.
   - **\*** plays a local game on this console instead.
3. The player who was waiting is the **host** and plays the **blue** Worrior (the left cage). The challenger plays the **yellow** one (the right cage).
4. Both players use **controller 1** on their own console.
5. The host drives the title: **\*** sets 3, 5 or 7 lives; **START** or the host's fire starts the game. A match is always two players.
6. In the dungeon either player can **PAUSE**. Only the host can restart (**START**) or quit to the title (**\***). **RESET** does nothing in a match.

**Details:**
- Your name comes from the Lobby's username (`GUESTnn` if there is none).
- Input runs a fixed number of ticks behind, so both consoles see the same game: 15 ticks (1/4 s) on fujinet.online for now, 10 once the carts run fujinet-firmware #2568 (Nagle off on N: TCP). The relay sets it (`--delay`).
- If the opponent leaves you see OPPONENT LEFT, or CONNECTION LOST if their connection dropped. Press RESET on the keypad for a new match.
- With no FujiNet link or no server, the game says so and starts a local game with two controllers on this console.

## How it works

**The image.** Wizard of Wor is a 16K cartridge at `$8000-$BFFF`, and in an image that talks to the FujiNet the cart's mailbox sits over `$B000-$B7FF`, where the game keeps code and data, and the claim over `$BFE0-$BFE7`, part of a pointer table. The netplay image is a flat 32K:

| Range | Contents |
|---|---|
| `$4000-$6FC5`, `$7895-$7FDA` | the netcode |
| `$6FC6-$7894`, `$7FDB-$7FEA` | the game's two blocks out of the mailbox's way, at the addresses where the stock cart already mirrors them (69 bytes change: `tools/relocmap.py`) |
| `$8000-$BFFF` | the game, patched in place; `$B000-$B7FF` the mailbox; `FUJI` at `$BFE0` |

**The tick.** The game works in three places: its VBI (players, bullets, cages, scoring), its third display interrupt (one monster a frame) and its main thread, which waits between passes.
- The interrupts now do the game's work only while the main thread waits, and the main thread waits at one of 32 patched places once per pass. Every console runs the same sequence of work, whatever its timing.
- One tick is one VBI's work, 60 a second. The VBI sends this console's input for tick T+10 and runs tick T when the opponent's input for T is in. If it isn't there yet, the frame is dropped: the picture keeps drawing, the game stands still.
- The game reads its clock, the sticks, the fire buttons, the keypad, the collision registers and POKEY's random numbers from registers each tick fills.
- The game's VBI starts on a fixed line, and the main thread goes on a fixed number of lines after it, on both consoles. The collisions come from what was drawn, so where the beam was matters.

**Checks and recovery.** Every 64 ticks both consoles checksum their state. On a mismatch the host pushes its state to the guest, including where its main thread was waiting; both go on from there.

**Patches.** `tools/patches.py` lists every byte changed in the original besides the relocation: 129 sites, all the same size as what they replace. Measurements and reasoning are in `PORTING.md` and `spikes/NOTES.md`.

## Building

You need cc65 (`ca65`, `ld65`), Python 3 and your own dump of the cartridge in `rom/` (see `rom/README.md`). Nothing in this repository contains the ROM.

```
make                       # build/wow_net.a52 (endpoint fujinet.online:9804)
make SRV_HOST=... SRV_PORT=...
make relay                 # server/c/wow-relay
```

Tests need the FujiNet MAME graft (`~/Workspace/mame-a5200`, from fujinet-firmware's `pico/atari-5200/emu/apply.sh`) and a fujinet-pc build (`FNPC_DIST`).

| Gate | What it proves |
|---|---|
| `make reloc` | Every reference into the moved blocks is relocated (a trace of the whole ROM) |
| `make mirror` | The relocated 16K plays frame for frame as the original, with no read of the mailbox or the claim |
| `make verify-org` | The relocated game as a flat 32K on the FujiNet cart plays as the original too |
| `make hook` | Every patch is declared; the cart rules hold (no stores into cart space, the mailbox read only by its own code) |
| `make det` | 12,000 ticks of fuzzed play, one build against another that drops frames and moves the network's time around: every tick's whole-state checksum equal. Two broken builds must diverge |
| `make lag` | Input goes through the delay: START and the stick answer exactly 14 ticks late in a 14-tick build |
| `make keys` | The match's key rules, asserted |
| `make lobby` | The relay's Lobby registration |
| `make rig` | Two MAMEs, two fujinet-pc, the relay in a private network namespace: 300 s, no CRC mismatch, 60 ticks/s, the cart guard clean |
| `make m4` | A desync is detected and repaired |
| `make peerleft` | OPPONENT LEFT and CONNECTION LOST |
| `make fullgame` | A match through the Worluk and the Wizard to GAME OVER, both BIOSes |
| `make wan` | The rig over an internet-like path to the relay (netem, 25 ± 4 ms each way): 60 ticks/s. Needs a fujinet-pc with fujinet-firmware #2568 (`FNPC_DIST`) |
| `make ladder` | All of the above but `wan`, in order |

`make play` opens two playable consoles side by side on this machine.

## The relay

`server/c` is the family's C relay (protocol 1): HELLO, LIST, JOIN, START, then INPUT, CRC and STATE forwarded between the two consoles. `server/wow-relay.service` runs it on fujinet.online:9804 and registers it with the FujiNet Lobby (appkey 0x2C).

## Credits

Wizard of Wor is © 1983 CBS Electronics, licensed from Bally Midway. This repository holds only the netplay code and tools; you need your own cartridge dump.
