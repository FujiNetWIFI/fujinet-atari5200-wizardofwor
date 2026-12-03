-- fuzzin.lua -- a reproducible input schedule for stock-game runs (mirror,
-- profile): a function of the frame number only, so two runs see the same.
--   local F = dofile(os.getenv("WOW_EMU") .. "/fuzzin.lua")
--   F.step(A, frame)   once a frame
-- Title: '#' (2 players) at 400, START at 500; then both sticks wander
-- (a direction held 8-60 frames, centred a quarter of the time), fire
-- taps; PAUSE on/off now and then; START again every FUZZ_RESTART frames.
local F = {}
local seed = tonumber(os.getenv("FUZZ_SEED") or "4660")
local restart = tonumber(os.getenv("FUZZ_RESTART") or "6000")
local DIRS = { { 0x72, 0x10 }, { 0x72, 0xD4 }, { 0x10, 0x72 }, { 0xD4, 0x72 } }
local st = { {}, {} }
local keyq = {}

local function lcg(s) return (s * 1103515245 + 12345) & 0x7FFFFFFF end
local r = seed
local function rnd(n) r = lcg(r); return (r >> 8) % n end

local function press(A, name, f, len)
  keyq[#keyq + 1] = { name = name, on = f, off = f + (len or 4) }
end

function F.step(A, f)
  if f == 400 then press(A, "#", f) end
  if f == 500 or (f > 500 and f % restart == 0) then press(A, "start", f) end
  if f > 1500 and f % 1777 == 0 then press(A, "pause", f); press(A, "pause", f + 90) end
  for i = #keyq, 1, -1 do
    local k = keyq[i]
    if f == k.on then A.key(k.name, true) end
    if f == k.off then A.key(k.name, false); table.remove(keyq, i) end
  end
  if f < 600 then return end
  for p = 1, 2 do
    local s = st[p]
    if not s.until_f or f >= s.until_f then
      s.until_f = f + 8 + rnd(53)
      if rnd(4) == 0 then s.x, s.y = nil, nil else
        local d = DIRS[rnd(4) + 1]; s.x, s.y = d[1], d[2] end
      A.stick(p, s.x, s.y)
    end
    if not s.fire_f or f >= s.fire_f then
      s.fire = not s.fire
      s.fire_f = f + (s.fire and 2 + rnd(6) or 5 + rnd(40))
      A.fire(p, s.fire)
    end
  end
end

-- FUZZ_CHEAT=N: every N main-loop passes in a dungeon, player 0's bullet
-- "hits" a live monster: just before the main loop reads the VBI's
-- missile-0 collision snapshot ($A0E5 LDA $0685), poke the snapshot and the
-- bullet's hit box ($0683/$0687/$068B, y = 0) onto monster slot s's
-- position ($0690+s, $0696+s), so the game's own hit test ($A6A9) kills it.
-- Coverage only (dungeons end, the Worluk and Wizard come).
function F.cheat_install(A)
  local n = tonumber(os.getenv("FUZZ_CHEAT") or "0")
  if n <= 0 then return end
  local passes = 0
  _G.__fz_cheat = A.prog:install_read_tap(0xA0E6, 0xA0E6, "cheat", function(off)
    passes = passes + 1
    if passes % n ~= 0 then return end
    for s = 0, 5 do
      local o = A.rd(0x0606 + 16 * s)
      if o ~= 0 and o ~= 0x81 and o ~= 0xFF and A.rd(0x0605 + 16 * s) ~= 9 then
        A.wr(0x0685, 1)
        A.wr(0x0683, 1)
        A.wr(0x0687, (A.rd(0x0696 + s) + 3) & 0xFF)
        A.wr(0x068B, (A.rd(0x0690 + s) + 3) & 0xFF)
        return
      end
    end
  end)
  -- the Worluk ($8F34) and the Wizard ($8FA7) are tested in the VBI on the
  -- live M0PF: at the BEQ after that LDA, claim a hit (A = 1, Z clear) on
  -- slot 0 with the same hit-box poke
  local vbin = 0
  local function boss(off)
    vbin = vbin + 1
    if vbin % (4 * n) ~= 0 then return end
    A.wr(0x0683, 1)
    A.wr(0x0687, (A.rd(0x0696) + 3) & 0xFF)
    A.wr(0x068B, (A.rd(0x0690) + 3) & 0xFF)
    A.cpu.state["A"].value = 1
    A.cpu.state["P"].value = A.cpu.state["P"].value & 0xFD
  end
  _G.__fz_boss1 = A.prog:install_read_tap(0x8F37, 0x8F37, "cheatw", boss)
  _G.__fz_boss2 = A.prog:install_read_tap(0x8FAA, 0x8FAA, "cheatz", boss)
end

return F
