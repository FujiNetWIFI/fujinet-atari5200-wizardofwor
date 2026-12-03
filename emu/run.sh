#!/usr/bin/env bash
# run.sh IMAGE [script] -- an Atari 5200 image in the grafted MAME
# (~/Workspace/mame-a5200). Headless when a Lua script is named
# (emu/<script>.lua), windowed otherwise.
#
#   CARTSLOT      fujinet (default): the FujiNet cartridge, which boots a
#                 claimed image at power-on and plans anything else itself;
#                 std: MAME's own a5200_rom slot (a 16K mirrors at $4000)
#   FUJINET_TCP   fujinet-pc BoIP endpoint (the cart device reads it)
#   SYSTEM        a5200 (4-port BIOS, default) or a5200a (2-port)
#   SECS          -seconds_to_run for scripts (default 600)
#   THROTTLE=1    real time (the two-console rigs); default -nothrottle
#   SNAPDIR       snapshot directory (default build/snap)
#
# MAME must run from its own tree or -autoboot_script is silently ignored,
# so every path is absolute.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
MAME="${MAME:-$HOME/Workspace/mame-a5200}"
ROMS="${ROMS:-$HOME/Workspace/mame/roms}"
IMG="$(realpath "${1:?usage: run.sh IMAGE [script]}")"
SCRIPT="${2:-}"
export WOW_EMU="$HERE/emu"
SNAPDIR="$(realpath -m "${SNAPDIR:-$HERE/build/snap}")"
mkdir -p "$SNAPDIR" "$HERE/build/cfg" "$HERE/build/nvram"
args=("${SYSTEM:-a5200}" -rompath "$ROMS")
if [ "${CARTSLOT:-fujinet}" = fujinet ]; then
    args+=(-cartslot fujinet)
fi
args+=(-cart "$IMG" -snapshot_directory "$SNAPDIR" -cfg_directory "$HERE/build/cfg"
       -nvram_directory "$HERE/build/nvram" -skip_gameinfo)
if [ -n "$SCRIPT" ]; then
    args+=(-autoboot_script "$HERE/emu/$SCRIPT.lua" -video none -sound none
           -seconds_to_run "${SECS:-600}")
    [ "${THROTTLE:-0}" = 1 ] || args+=(-nothrottle)
else
    args+=(-window -nomax)
fi
cd "$MAME"
exec ./a5200 "${args[@]}"
