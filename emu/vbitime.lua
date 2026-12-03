-- vbitime.lua -- where the VBI's time goes: VCOUNT at NET_DVBI's entry and
-- at its ALIGN call, histograms (labels from VT_LBL).
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local lbl = {}
for line in io.lines(os.getenv("VT_LBL")) do
  local a, n = line:match("al%s+(%x+)%s+%.(%S+)")
  if a then lbl[n] = tonumber(a, 16) end
end
local H = { entry = {}, align = {}, gate = {} }
local function hist(t, v) t[v] = (t[v] or 0) + 1 end
local quiet = false
local function vc() quiet = true; local v = A.rd(0xD40B); quiet = false; return v end
_G.__vt1 = A.prog:install_read_tap(lbl.NET_DVBI + 1, lbl.NET_DVBI + 1, "e", function() if not quiet then hist(H.entry, vc()) end end)
_G.__vt2 = A.prog:install_read_tap(lbl.ALIGN + 1, lbl.ALIGN + 1, "a", function() if not quiet then hist(H.align, vc()) end end)
_G.__vt3 = A.prog:install_read_tap(lbl.NET_GATE + 1, lbl.NET_GATE + 1, "g", function() if not quiet then hist(H.gate, vc()) end end)
local f = 0
A.every_frame(function()
  f = f + 1
  if f >= tonumber(os.getenv("VT_FRAMES") or "6000") then
    for k, t in pairs(H) do
      local s = {}
      for v, n in pairs(t) do s[#s + 1] = { v, n } end
      table.sort(s, function(a, b) return a[1] < b[1] end)
      local o = {}
      for _, p in ipairs(s) do o[#o + 1] = p[1] .. ":" .. p[2] end
      print(k .. " " .. table.concat(o, " "))
    end
    A.exit()
  end
end)
