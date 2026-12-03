-- mirror.lua -- the relocation proof's run: no read of the arena or the
-- claim (CPU or ANTIC), and a RAM image every MIR_EVERY frames.
--   MIR_OUT     RAM dumps ($0000-$3FFF, 16K each) appended here
--   MIR_LOG     read report
--   MIR_FRAMES  frames to run (default 20000)
--   MIR_EVERY   dump period (default 8)
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local F = dofile(os.getenv("WOW_EMU") .. "/fuzzin.lua")
F.cheat_install(A)
local nfr = tonumber(os.getenv("MIR_FRAMES") or "20000")
local every = tonumber(os.getenv("MIR_EVERY") or "8")
local out = assert(io.open(os.getenv("MIR_OUT"), "wb"))
local log = assert(io.open(os.getenv("MIR_LOG"), "w"))
local st_pc = A.cpu.state["CURPC"]
local hits, shown = 0, 0
local f = 0
local cov = {}
local function tap(off)
  hits = hits + 1
  if shown < 20 then
    shown = shown + 1
    log:write(string.format("READ $%04X pc $%04X frame %d\n", off, st_pc.value, f))
  end
end
_G.__mt1 = A.prog:install_read_tap(0xB000, 0xB7FF, "arena", tap)
_G.__mt2 = A.prog:install_read_tap(0xBFE0, 0xBFE7, "claim", tap)
-- which bytes of the moved block were read (opcode fetches included)
local seen = {}
_G.__mt3 = A.prog:install_read_tap(0x6FC6, 0x7894, "moved", function(off) seen[off] = true end)
_G.__mt4 = A.prog:install_read_tap(0x7FDB, 0x7FEA, "moved2", function(off) seen[off] = true end)
A.every_frame(function()
  f = f + 1
  F.step(A, f)
  local key = string.format("h=%02X%02X dl=%02X%02X 6DA=%02X lvl=%02X BA=%02X", A.rd(0x21), A.rd(0x20),
    A.rd(0x06), A.rd(0x05), A.rd(0x06DA), A.rd(0x06A1), A.rd(0xBA))
  cov[key] = (cov[key] or 0) + 1
  if f % every == 0 then
    out:write(A.prog:read_range(0x0000, 0x3FFF, 8))
  end
  if f >= nfr then
    local ks = {}
    for k, v in pairs(cov) do ks[#ks + 1] = k end
    table.sort(ks)
    for _, k in ipairs(ks) do log:write(string.format("COV %s %d\n", k, cov[k])) end
    local sk = {}
    for a in pairs(seen) do sk[#sk + 1] = a end
    table.sort(sk)
    for _, a in ipairs(sk) do log:write(string.format("SEEN %04X\n", a)) end
    log:write(string.format("frames %d arena/claim reads %d\n", f, hits))
    log:close(); out:close()
    A.exit()
  end
end)
