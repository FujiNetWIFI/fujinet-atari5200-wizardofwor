-- colltrace.lua -- debugging: per frame near CT_FROM..CT_TO ticks, the raw
-- M0PL the VBI reads, FR_SIM, and where main was when DLI#1 and the VBI hit.
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local lbl = {}
for line in io.lines(os.getenv("VT_LBL")) do
  local a, n = line:match("al%s+(%x+)%s+%.(%S+)")
  if a then lbl[n] = tonumber(a, 16) end
end
local from, to = tonumber(os.getenv("CT_FROM")), tonumber(os.getenv("CT_TO"))
local st = A.cpu.state["CURPC"]
local sp = A.cpu.state["SP"]
local quiet = false
local function q(a) quiet = true; local v = A.rd(a); quiet = false; return v end
local function tick() return q(0x305) + 256 * q(0x306) end
local rec = {}
_G.__ct1 = A.prog:install_read_tap(0xC008, 0xC008, "m0pl", function()
  if quiet then return end
  local pc = st.value
  if pc >= lbl.COLL_CAPTURE and pc < lbl.COLL_CAPTURE + 24 then rec.vbi = q(0xC008) end
  if pc >= lbl.NET_D1 and pc < lbl.NET_D1 + 8 then rec.d1 = q(0xC008) end
end)
_G.__ct2 = A.prog:install_read_tap(0xFFFA, 0xFFFA, "nmi", function()
  if quiet then return end
  local s = sp.value & 0xFF
  local pc = q(0x100 + ((s + 2) & 0xFF)) | (q(0x100 + ((s + 3) & 0xFF)) << 8)
  local vc = q(0xD40B)
  if vc >= 70 and vc <= 80 then rec.d1pc = pc; rec.d1vc = vc end
end)
A.every_frame(function()
  local t = tick()
  if t >= from and t <= to then
    print(string.format("t%d sim%d vbiM0PL=%s d1M0PL=%s d1pc=%04X vend=%02X late=%02X b4=%02X b2=%02X cc=%02X c8=%02X",
      t, q(0x032B), tostring(rec.vbi), tostring(rec.d1), rec.d1pc or 0, q(0x032C), q(0x032D),
      q(0xB4), q(0xB2), q(0xCC), q(0xC8)))
  end
  rec = {}
  if t > to then A.exit() end
end)
