-- det.lua -- the determinism gate's recorder. TRACE builds write each tick's
-- whole-state checksum into STAT (TRACE_LO/HI, then its tick, high byte
-- last); this logs one line per tick, "T tick crc", and at DET_TICKS where
-- the run went (a run that never left the title agrees with anything): the
-- modes, the deepest dungeon, the Worluk and the Wizard, game overs.
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local STAT = 0x0300
local want = tonumber(os.getenv("DET_TICKS") or "12000")
local n = 0
local dump = {}
for v in string.gmatch(os.getenv("DET_DUMP") or "", "%d+") do dump[tonumber(v)] = true end
local modes, maxlvl, ba, over, paused = {}, 0, {}, 0, 0
local lastover, lastpause = 0, 0
_G.__dt = A.prog:install_write_tap(STAT + 0x1F, STAT + 0x1F, "trace", function(off, data)
  local tick = A.rd(STAT + 0x1E) | (data << 8)
  local crc = A.rd(STAT + 0x1C) | (A.rd(STAT + 0x1D) << 8)
  print(string.format("T %d %04X", tick, crc))
  n = n + 1
  if dump[tick] then
    local regs = { {0x19,1},{0x20,7},{0x7D,1},{0x81,0x7F},{0x27,2},{0x0600,0xBC},{0x06C0,0x40},
                   {0x0E00,0xDC},{0x3F00,0x78},{0x0341,3},{0x0358,16} }
    for _, r in ipairs(regs) do
      for i = 0, r[2] - 1 do print(string.format("D %d %04X %02X", tick, r[1] + i, A.rd(r[1] + i))) end
    end
  end
end)
A.every_frame(function()
  local h = A.rd(0x20) | (A.rd(0x21) << 8)
  local dl = A.rd(0x05) | (A.rd(0x06) << 8)
  modes[string.format("%04X/%04X", h, dl)] = true
  local lvl = A.rd(0x06A1)
  if lvl > maxlvl and lvl < 0x40 then maxlvl = lvl end
  ba[A.rd(0xBA)] = true
  local o = A.rd(0x83)
  if o ~= 0 and lastover == 0 then over = over + 1 end
  lastover = o
  local p = A.rd(0x84)
  if p ~= 0 and lastpause == 0 then paused = paused + 1 end
  lastpause = p
  if n > want then
    local m = {}
    for k in pairs(modes) do m[#m + 1] = k end
    table.sort(m)
    local b = {}
    for k in pairs(ba) do b[#b + 1] = string.format("%02X", k) end
    table.sort(b)
    local s = {}
    for i = 0x27, 0x34 do s[#s + 1] = string.format("%02X", A.rd(STAT + i)) end
    print(string.format("END level %d BA %s overs %d pauses %d modes %s stat %s",
      maxlvl, table.concat(b, ","), over, paused, table.concat(m, ","), table.concat(s, " ")))
    A.snap()
    A.exit()
  end
end)
