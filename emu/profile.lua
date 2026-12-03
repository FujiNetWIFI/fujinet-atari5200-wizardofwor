-- profile.lua -- M0: how stock Wizard of Wor splits its work between the
-- VBI, the DLIs and the main thread, and when each runs in the frame.
-- Run on the relocated 16K (build/wow16m.bin, CARTSLOT=std): it is the stock
-- game, frame for frame (make mirror).
--
-- Contexts (a stack, unwound by the stack pointer):
--   B  before the game's reset code $82F2 first runs
--   M  main thread
--   V  VBI (NMI, NMIST bit 6)
--   1 2 3  gameplay DLI $9BD3 entered with $80 = 0, 1, >= 2
--   T  title DLI $84C3        K  IRQ (the keypad)
--
-- Output (tools/m0_report.py reads it):
--   W addr ctx*n ...           RAM writes $0000-$3FFF
--   WP addr ctx pc ...         up to 4 writer PCs per context
--   R addr ctx*n ...           CPU reads of RAM (ANTIC's DMA filtered out)
--   RP addr ctx pc ...         up to 4 reader PCs per context
--   MPC v|3 pc n               where main was when the VBI / DLI#3 hit
--   EV name vpos n             scanline histograms of marked events
--   SITE pc vpos-min vpos-max n ctx   every executed read of a watched register
--   DW ctx pc lo-hi vmin vmax n        writes into the bitmap / PMG by main
--   GP ...                     gameplay frame structure counters
--   SLOT ...                   which slot the P1 stick moves
--   SPLOW sp ctx:pc
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local F = dofile(os.getenv("WOW_EMU") .. "/fuzzin.lua")
F.cheat_install(A)
local nframes = tonumber(os.getenv("PROF_FRAMES") or "108000")
local cheat = tonumber(os.getenv("PROF_CHEAT") or "0")
local cpu, prog = A.cpu, A.prog
local st_pc = cpu.state["CURPC"]
local st_sp = cpu.state["SP"]
local st_x, st_y = cpu.state["X"], cpu.state["Y"]
local scr = manager.machine.screens[":screen"]

local quiet = false
local function qrd(a) quiet = true; local v = A.rd(a); quiet = false; return v end
local function vpos() return qrd(0xD40B) end   -- ANTIC VCOUNT: scanline / 2

-- the image, for decoding the instruction at CURPC without tapping it
local ROM = {}
do
  local f = assert(io.open(os.getenv("PROF_ROM"), "rb"))
  local d = f:read("a"); f:close()
  for i = 1, #d do ROM[0x8000 + i - 1] = d:byte(i); ROM[0x4000 + i - 1] = d:byte(i) end
end
local function byte(a) return ROM[a] or qrd(a) end

-- addressing modes, as BB's profile: is a read the CPU's (vs ANTIC DMA)?
local MODE = {}
for i = 0, 255 do
  local c, bbb = i & 3, (i >> 2) & 7
  local m = 0
  if c == 1 or c == 3 then m = ({ 9, 2, 1, 5, 10, 3, 7, 6 })[bbb + 1]
  else m = ({ 1, 2, 0, 5, 0, 3, 0, 6 })[bbb + 1] end
  MODE[i] = m
end
for _, op in ipairs({ 0x10, 0x30, 0x50, 0x70, 0x90, 0xB0, 0xD0, 0xF0 }) do MODE[op] = 11 end
for _, op in ipairs({ 0x00, 0x40, 0x60, 0x08, 0x28, 0x48, 0x68, 0x88, 0xA8, 0xC8, 0xE8,
                      0x18, 0x38, 0x58, 0x78, 0x98, 0xB8, 0xD8, 0xF8, 0x8A, 0x9A, 0xAA, 0xBA,
                      0xCA, 0xEA, 0x0A, 0x2A, 0x4A, 0x6A }) do MODE[op] = 0 end
MODE[0x20] = 5; MODE[0x4C] = 5; MODE[0x6C] = 8
MODE[0x96] = 4; MODE[0xB6] = 4
MODE[0xBE] = 7; MODE[0x9E] = 7
MODE[0xA0] = 1; MODE[0xA2] = 1; MODE[0xC0] = 1; MODE[0xE0] = 1
local function is_cpu(a, pc)
  if a >= pc and a <= pc + 2 then return true end
  local op = byte(pc)
  local m = MODE[op]
  if m == 0 or m == 1 or m == 11 then
    return op == 0x48 or op == 0x68 or op == 0x08 or op == 0x28 or op == 0x60 or op == 0x40 or op == 0x00
  end
  local lo = byte(pc + 1)
  if m == 2 then return a == lo end
  if m == 3 then return a == ((lo + st_x.value) & 0xFF) or a == lo end
  if m == 4 then return a == ((lo + st_y.value) & 0xFF) or a == lo end
  local w = lo | (byte(pc + 2) << 8)
  if m == 5 then return a == w end
  if m == 6 or m == 7 then
    local i = (m == 6) and st_x.value or st_y.value
    local e = (w + i) & 0xFFFF
    return a == e or a == ((w & 0xFF00) | (e & 0xFF))
  end
  if m == 8 then return a == w or a == ((w & 0xFF00) | ((w + 1) & 0xFF)) end
  if m == 9 then
    local z = (lo + st_x.value) & 0xFF
    if a == z or a == ((z + 1) & 0xFF) or a == lo then return true end
    return a == (qrd(z) | (qrd((z + 1) & 0xFF) << 8))
  end
  if m == 10 then
    if a == lo or a == ((lo + 1) & 0xFF) then return true end
    local t = qrd(lo) | (qrd((lo + 1) & 0xFF) << 8)
    local e = (t + st_y.value) & 0xFFFF
    return a == e or a == ((t & 0xFF00) | (e & 0xFF))
  end
  return false
end

-- ---------------------------------------------------------------- contexts
local stk, kind = {}, {}
local booted = false
local function sp() return st_sp.value & 0xFF end
local function ctx()
  local s = sp()
  local n = #stk
  while n > 0 and s >= stk[n] do stk[n] = nil; kind[n] = nil; n = n - 1 end
  if not booted then return "B" end
  if n == 0 then return "M" end
  return kind[n]
end

local function hist(t, k) t[k] = (t[k] or 0) + 1 end
local EV = {}
local function ev(name) local e = EV[name]; if not e then e = {}; EV[name] = e end; hist(e, vpos()) end
local MPC = { v = {}, ["3"] = {} }
local nframe = 0
local gameplay = false     -- this frame: handler $8EA8 and DL $2110
local GP = { frames = 0, main_before_d3 = 0, main_after_d3 = 0, main_none = 0,
             vbi_parked = 0, vbi_busy = 0, d3_parked = 0, d3_busy = 0, d3 = 0, iters = {} }
local main_waited = false  -- main reached the $A093 wait since the last VBI
local d3_seen = false
local iter_n = 0

local function interrupted_pc()
  local s = sp()
  return qrd(0x100 + ((s + 2) & 0xFF)) | (qrd(0x100 + ((s + 3) & 0xFF)) << 8)
end
local function in_main_wait(pc) return pc >= 0xA093 and pc <= 0xA098 end

_G.__pv = prog:install_read_tap(0xFFFA, 0xFFFF, "vec", function(off)
  if off == 0xFFFA then
    local outer = ctx()
    local nmist = qrd(0xD40F)
    local k
    if (nmist & 0x80) ~= 0 then
      local vd = qrd(0x0206) | (qrd(0x0207) << 8)
      if vd == 0x9BD3 then
        local i = qrd(0x80)
        k = (i == 0) and "1" or ((i == 1) and "2" or "3")
      elseif vd == 0x84C3 then k = "T" else k = "D" end
    else
      k = "V"
    end
    if booted and outer == "M" then
      local pc = interrupted_pc()
      if k == "V" then hist(MPC.v, pc) elseif k == "3" then hist(MPC["3"], pc) end
      if gameplay and k == "3" then
        GP.d3 = GP.d3 + 1
        if in_main_wait(pc) then GP.d3_parked = GP.d3_parked + 1 else GP.d3_busy = GP.d3_busy + 1 end
      end
    end
    if k == "V" and booted then
      if gameplay then
        GP.frames = GP.frames + 1
        if not main_waited then GP.main_none = GP.main_none + 1 end
        hist(GP.iters, iter_n)
      end
      main_waited = false; d3_seen = false; iter_n = 0
    end
    if k == "3" then d3_seen = true; ev("dli3") end
    if k == "1" then ev("dli1") end
    if k == "2" then ev("dli2") end
    stk[#stk + 1] = sp() + 3
    kind[#kind + 1] = k
  elseif off == 0xFFFE then
    ctx(); stk[#stk + 1] = sp() + 3; kind[#kind + 1] = "K"
  end
end)

_G.__pboot = prog:install_read_tap(0x82F3, 0x82F3, "boot", function(off)
  if not booted then booted = true; print(string.format("BOOT frame %d", nframe)) end
end)

-- the main loop's wait: LDA $02 at $A093 (operand $A094)
_G.__pmw = prog:install_read_tap(0xA094, 0xA094, "mainwait", function(off)
  if quiet or ctx() ~= "M" then return end
  if not main_waited then
    main_waited = true
    iter_n = iter_n + 1
    if gameplay then
      ev("mainwait")
      if d3_seen then GP.main_after_d3 = GP.main_after_d3 + 1 else GP.main_before_d3 = GP.main_before_d3 + 1 end
    end
  end
end)
-- the gameplay VBI's end: HITCLR at $948A (STA $C01E, operand $948B)
_G.__phc = prog:install_read_tap(0x948B, 0x948B, "hitclr", function(off)
  if quiet then return end
  ev("hitclr_" .. ctx())
end)
-- the gameplay VBI handler's entry $8EA8 (operand $8EA9)
_G.__pgv = prog:install_read_tap(0x8EA9, 0x8EA9, "gvbi", function(off)
  if quiet then return end
  ev("gvbi")
end)
-- the VBI's exit to the BIOS ($FCB2 operand fetch from game code is not
-- tappable; the BIOS RTI path is): record the vpos when the deferred VBI
-- body hands back
_G.__pfcb2 = prog:install_read_tap(0xFCB2, 0xFCB2, "fcb2", function(off)
  if quiet then return end
  local k = ctx()
  if k == "V" then ev("vbi_exit") elseif k == "3" then ev("dli3_exit") end
end)

-- watched register reads: collisions, triggers, RANDOM, RTCLOK, pots
local SITES = {}
local function site_tap(lo, hi, name)
  _G["__ps" .. name] = prog:install_read_tap(lo, hi, name, function(off)
    if quiet or not booted then return end
    local pc = st_pc.value
    if not is_cpu(off, pc) or (off >= pc and off <= pc + 2) then return end
    local k = ctx()
    local key = string.format("%04X %s %04X", pc, k, off)
    local e = SITES[key]
    local v = vpos()
    if not e then e = { lo = v, hi = v, n = 0 }; SITES[key] = e end
    if v < e.lo then e.lo = v end
    if v > e.hi then e.hi = v end
    e.n = e.n + 1
  end)
end
site_tap(0xC000, 0xC013, "gtia")
site_tap(0xE80A, 0xE80A, "random")
site_tap(0x0001, 0x0002, "rtclk")
site_tap(0x0011, 0x0018, "pots")
site_tap(0x0019, 0x0019, "key")

-- ---------------------------------------------------------------- RAM
local W, WP, R, RP = {}, {}, {}, {}
local DW = {}
local splow, splow_who = 0x1FF, ""
local function bump(t, a, k) local e = t[a]; if not e then e = {}; t[a] = e end; e[k] = (e[k] or 0) + 1 end
local function addpc(t, a, k, pc)
  local key = a * 256 + string.byte(k)
  local e = t[key]
  if not e then e = { a = a, k = k }; t[key] = e end
  if #e < 4 then
    for _, p in ipairs(e) do if p == pc then return end end
    e[#e + 1] = pc
  end
end
_G.__pw = prog:install_write_tap(0x0000, 0x3FFF, "pw", function(off, data)
  local k = ctx()
  local pc = st_pc.value
  bump(W, off, k)
  addpc(WP, off, k, pc)
  if off >= 0x100 and off <= 0x1FF and booted and off < splow then
    splow, splow_who = off, string.format("%s:%04X", k, pc)
  end
  if gameplay and k == "M" and ((off >= 0x3500 and off <= 0x3E87) or (off >= 0x0980 and off <= 0x0BFF)) then
    local key = string.format("%04X %s", pc, off >= 0x3500 and "BMP" or "PMG")
    local e = DW[key]
    local v = vpos()
    if not e then e = { lo = off, hi = off, vl = v, vh = v, n = 0 }; DW[key] = e end
    if off < e.lo then e.lo = off end
    if off > e.hi then e.hi = off end
    if v < e.vl then e.vl = v end
    if v > e.vh then e.vh = v end
    e.n = e.n + 1
  end
end)
_G.__pr = prog:install_read_tap(0x0000, 0x3FFF, "pr", function(off)
  if quiet or (off >= 0x100 and off < 0x200) then return end
  local pc = st_pc.value
  if not is_cpu(off, pc) then return end
  local k = ctx()
  bump(R, off, k)
  addpc(RP, off, k, pc)
end)

-- ---------------------------------------------------------------- slot probe
-- after the first 2-player game starts: P1's stick only, then P2's only
local probe = { phase = 0 }
local function slot_probe(f)
  if probe.phase == 0 and gameplay and f > 1500 then
    probe.phase = 1; probe.t = f
    probe.b = { qrd(0xB2), qrd(0xB3), qrd(0xB4), qrd(0xB5) }
  end
end

-- ---------------------------------------------------------------- driver
local hdl_seen = {}
A.every_frame(function()
  nframe = nframe + 1
  -- this frame's mode, for the frame that is about to be drawn
  local h = qrd(0x20) | (qrd(0x21) << 8)
  local dl = qrd(0x05) | (qrd(0x06) << 8)
  gameplay = (h == 0x8EA8 and dl == 0x2110)
  hdl_seen[string.format("%04X/%04X", h, dl)] = (hdl_seen[string.format("%04X/%04X", h, dl)] or 0) + 1
  F.step(A, nframe)
  -- PROF_CHEAT=1: every 2400 gameplay frames, mark every monster slot done
  -- so the dungeon ends (coverage of the Worluk/Wizard/bonus paths)
  if cheat == 1 and gameplay and GP.frames % 2400 == 2399 then
    for s = 0, 5 do A.wr(0x0605 + 16 * s, A.rd(0x0605 + 16 * s) | 1) end
  end
  if nframe % 18000 == 0 then io.stderr:write(string.format("profile: %d s\n", nframe // 60)) end
  if nframe >= nframes then
    local function sorted(t) local a = {}; for k in pairs(t) do a[#a + 1] = k end; table.sort(a); return a end
    local function kv(e)
      local s = {}
      for _, k in ipairs({ "B", "M", "V", "1", "2", "3", "T", "D", "K" }) do
        if e[k] then s[#s + 1] = k .. "*" .. e[k] end
      end
      return table.concat(s, " ")
    end
    for _, a in ipairs(sorted(W)) do print(string.format("W %04X %s", a, kv(W[a]))) end
    for _, key in ipairs(sorted(WP)) do
      local e = WP[key]; local s = {}
      for _, p in ipairs(e) do s[#s + 1] = string.format("%04X", p) end
      print(string.format("WP %04X %s %s", e.a, e.k, table.concat(s, " ")))
    end
    for _, a in ipairs(sorted(R)) do print(string.format("R %04X %s", a, kv(R[a]))) end
    for _, key in ipairs(sorted(RP)) do
      local e = RP[key]; local s = {}
      for _, p in ipairs(e) do s[#s + 1] = string.format("%04X", p) end
      print(string.format("RP %04X %s %s", e.a, e.k, table.concat(s, " ")))
    end
    for _, w in ipairs({ "v", "3" }) do
      for _, pc in ipairs(sorted(MPC[w])) do print(string.format("MPC %s %04X %d", w, pc, MPC[w][pc])) end
    end
    for _, name in ipairs(sorted(EV)) do
      for _, v in ipairs(sorted(EV[name])) do print(string.format("EV %s %d %d", name, v, EV[name][v])) end
    end
    for _, key in ipairs(sorted(SITES)) do
      local e = SITES[key]
      print(string.format("SITE %s %d %d %d", key, e.lo, e.hi, e.n))
    end
    for _, key in ipairs(sorted(DW)) do
      local e = DW[key]
      print(string.format("DW %s %04X-%04X v%d-%d %d", key, e.lo, e.hi, e.vl, e.vh, e.n))
    end
    print(string.format("GP frames %d main_before_d3 %d main_after_d3 %d main_none %d d3 %d d3_parked %d d3_busy %d",
      GP.frames, GP.main_before_d3, GP.main_after_d3, GP.main_none, GP.d3, GP.d3_parked, GP.d3_busy))
    for _, n in ipairs(sorted(GP.iters)) do print(string.format("GPITER %d %d", n, GP.iters[n])) end
    for _, k in ipairs(sorted(hdl_seen)) do print(string.format("MODE %s %d", k, hdl_seen[k])) end
    print(string.format("SPLOW %02X %s", splow & 0xFF, splow_who))
    print(string.format("FRAMES %d", nframe))
    A.exit()
  end
end)
