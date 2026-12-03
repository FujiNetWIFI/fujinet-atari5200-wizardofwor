local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local st = A.cpu.state["CURPC"]
local n = { w685 = 0, a0e5 = 0, hit = 0, kill = 0, a0f1 = 0 }
local lbl = {}
for line in io.lines(os.getenv("VT_LBL")) do
  local a, nm = line:match("al%s+(%x+)%s+%.(%S+)")
  if a then lbl[nm] = tonumber(a, 16) end
end
_G.__c1 = A.prog:install_write_tap(0x0685, 0x0685, "w", function(off, d) if d ~= 0 then n.w685 = n.w685 + 1; n.lastpc = st.value end end)
_G.__c2 = A.prog:install_read_tap(0xA0E6, 0xA0E6, "r", function() n.a0e5 = n.a0e5 + 1; if A.rd(0x0685) ~= 0 then n.a0f1 = n.a0f1 + 1 end end)
_G.__c3 = A.prog:install_read_tap(0x9E4A, 0x9E4A, "k", function() n.kill = n.kill + 1 end)
_G.__c4 = A.prog:install_read_tap(lbl.quick_box + 1, lbl.quick_box + 1, "q", function() n.hit = n.hit + 1 end)
local f = 0
A.every_frame(function()
  f = f + 1
  if f % 1200 == 0 then
    print(string.format("f%d tick %d w685 %d (pc %04X) mainreads %d seen1 %d quickbox %d kills %d lvl %d",
      f, A.rd(0x305) + 256 * A.rd(0x306), n.w685, n.lastpc or 0, n.a0e5, n.a0f1, n.hit, n.kill, A.rd(0x06A1)))
  end
  if f >= 7200 then A.exit() end
end)
