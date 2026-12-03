# rom/

Put your own dump of Wizard of Wor (Atari 5200, CBS Electronics, 1983) here,
under any name. It is not in this repository and must never be committed
(`.gitignore` excludes everything in `rom/` except this file, and every
`.a52`/`.bin`).

`tools/romfile.py` finds it by its SHA-1 and refuses anything else:

| | |
|---|---|
| Size | 16384 bytes, a 16K one-chip cart |
| SHA-1 | `49debdf3c133fde9905d6d9137da5d8dff8d6283` |
| CRC32 | `D6F7DDFD` |

The file maps `$8000-$BFFF` (file offset 0 = `$8000`); a one-chip cart also
answers at `$4000-$7FFF`.
