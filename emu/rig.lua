-- rig.lua -- one console of the two-player rig. Prints the STAT block every
-- STAT_EVERY seconds and once more as FINAL, and every SIM_EVERY ticks a
-- hash of the sim state taken as the gate feeds that tick ("SIM tick
-- hash"): the two consoles' lists must agree tick for tick. Carries the
-- cart guard (emu/guard.lua) with GUARD_IMG.
--   RIG_SECS     run length (emulated seconds)
--   RIG_LBL      the image's ld65 label file (the CRC's regions, STAT cells)
--   M4_AT        if set: this many seconds into the match, poke M4_ADDR :=
--                M4_VAL (a desync, for make m4)
--   SHOT_TICKS   if set: a snapshot shotNNNNN.png when the gate feeds each
--                of these ticks (comma list), for the README
--   SCREEN_TEXT  1 = print our own text screen at the end
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local G = os.getenv("GUARD_IMG") and dofile(os.getenv("WOW_EMU") .. "/guard.lua") or nil
local P = os.getenv("PUMPSTAT") and dofile(os.getenv("WOW_EMU") .. "/pumpstat.lua") or nil
local STAT = 0x0300
local secs = tonumber(os.getenv("RIG_SECS") or "90")
local every = tonumber(os.getenv("STAT_EVERY") or "10")
local sim_every = tonumber(os.getenv("SIM_EVERY") or "128")
local m4_at = tonumber(os.getenv("M4_AT") or "-1")
local m4_addr = tonumber(os.getenv("M4_ADDR") or "0x0667")    -- slot 0's lives
local m4_val = tonumber(os.getenv("M4_VAL") or "0x09")
local text = os.getenv("SCREEN_TEXT") == "1"
local shots = {}
for t in (os.getenv("SHOT_TICKS") or ""):gmatch("%d+") do shots[tonumber(t)] = true end
local NAMES = { "ACTIVE", "ROLE", "DROPPED", "WHY", "PSCR", "TLO", "THI", "SLIP",
  "REJ", "TMO", "ERR", "HOLD", "PEND", "LEAD", "STL", "RSY", "HLD", "GATE",
  "WAITED", "DELAY", "WMLO", "WMHI", "CRCLO", "CRCHI", "MIS", "MODE", "SES",
  "POLL" }
-- the hooks' counters, STAT + $27..
local HOOKS = { [0x2D] = "LATE", [0x2E] = "DPARK", [0x2F] = "D3VBI", [0x30] = "SLATE", [0x2C] = "VEND", [0x33] = "LWANT", [0x34] = "LWAS" }

local LBL = {}
if os.getenv("RIG_LBL") then
  for line in io.lines(os.getenv("RIG_LBL")) do
    local a, n = line:match("^al%s+(%x+)%s+%.(%S+)")
    if n then LBL[n] = tonumber(a, 16) end
  end
end
-- the sim's regions: the CRC's part of the image table (src/netcode/image.inc)
local REGIONS = {}
do
  local on = false
  for line in io.lines(os.getenv("WOW_EMU") .. "/../src/netcode/image.inc") do
    if line:match("^IMG_TBL:") then on = true
    elseif line:match("^IMG_CK_END:") then break
    elseif on then
      local a, n = line:match("%.word%s+(%S+),%s*(%S+)")
      if a then
        local addr = a:match("^%$(%x+)$") and tonumber(a:sub(2), 16) or LBL[a]
        local cnt = n:match("^%$(%x+)$") and tonumber(n:sub(2), 16) or tonumber(n)
        if addr and cnt then REGIONS[#REGIONS + 1] = { addr, cnt } end
      end
    end
  end
end

local frame, started, poked = 0, nil, false
local shot_ses = os.getenv("SHOT_SES") == "1"
local ses_last, ses_at = -1, 0
local lastmode = ""

local function simhash()
  local h = 2166136261
  for _, r in ipairs(REGIONS) do
    for a = r[1], r[1] + r[2] - 1 do
      h = ((h ~ A.rd(a)) * 16777619) & 0xFFFFFFFF
    end
  end
  return h
end

local function tick() return A.rd(STAT + 5) + 256 * A.rd(STAT + 6) end

-- the gate writes FED_LO then FED_HI once it has fed a tick
_G.__fed = A.prog:install_write_tap(STAT + 0x23, STAT + 0x23, "fed", function(off, data)
  local t = A.rd(STAT + 0x22) | (data << 8)
  if A.rd(STAT + 0x19) == 1 and sim_every > 0 and t % sim_every == 0 then
    print(string.format("SIM %d %08X", t, simhash()))
    if os.getenv("SIM_DUMP") then
      local s = {}
      for _, r in ipairs(REGIONS) do
        for a = r[1], r[1] + r[2] - 1 do s[#s + 1] = string.format("%02X", A.rd(a)) end
      end
      print(string.format("SIMD %d %s", t, table.concat(s)))
    end
  end
  if shots[t] then
    shots[t] = nil
    manager.machine.screens[":screen"]:snapshot(string.format("shot%05d.png", t))
  end
end)

local function stat(tag)
  local t = {}
  for i, n in ipairs(NAMES) do
    t[#t + 1] = string.format("%s=%02X", n, A.rd(STAT + i - 1))
  end
  for o, n in pairs(HOOKS) do t[#t + 1] = string.format("%s=%02X", n, A.rd(STAT + o)) end
  print(string.format("%s t=%.1f tick=%d NFR=%d %s LIVES=%d-%d LVL=%d GUARD=%d SPLOW=%03X", tag,
    A.now(), tick(), A.rd(STAT + 0x20) + 256 * A.rd(STAT + 0x21), table.concat(t, " "),
    A.rd(0x0667), A.rd(0x0668), A.rd(0x06A1), G and G.count() or -1, G and G.splow() or 0))
end

local function screen()
  for r = 0, 23 do
    local s = A.text(0x3500 + r * 40, 40)
    if #s > 0 then print(string.format("SCR %2d %s", r, s)) end
  end
end

A.every_frame(function()
  frame = frame + 1
  if shot_ses then
    local ses = A.rd(STAT + 0x1A)
    if ses ~= ses_last then ses_last, ses_at = ses, frame end
    if (ses == 3 and frame - ses_at == 150) or (ses == 4 and frame - ses_at == 40) then
      manager.machine.screens[":screen"]:snapshot(string.format("session%d.png", ses))
    end
  end
  if not started and A.rd(STAT + 0x19) == 1 and A.rd(STAT + 0x1A) == 5 then
    started = frame
    print(string.format("MATCH t=%.1f role=%d delay=%d", A.now(), A.rd(STAT + 1), A.rd(STAT + 0x13)))
  end
  if started and A.rd(STAT) == 1 then
    -- the game's phases: the mode's VBI, the display list, the dungeon,
    -- the Worluk/Wizard, game over, paused
    local m = string.format("%02X%02X/%02X%02X lvl %d BA %02X over %d pause %d",
      A.rd(0x21), A.rd(0x20), A.rd(0x06), A.rd(0x05), A.rd(0x06A1), A.rd(0xBA), A.rd(0x83), A.rd(0x84))
    if m ~= lastmode then
      lastmode = m
      print(string.format("PH tick %d %s", tick(), m))
    end
  end
  if started and m4_at >= 0 and not poked and frame - started >= m4_at * 60 then
    poked = true
    A.wr(m4_addr, m4_val)
    print(string.format("POKE $%04X := $%02X at tick %d", m4_addr, m4_val, tick()))
  end
  if every > 0 and frame % (every * 60) == 0 then stat("STAT") end
  if frame >= secs * 60 then
    A.snap()
    stat("FINAL")
    if P then P.report() end
    if text then screen() end
    A.exit()
  end
end)
