-- guard.lua -- the cart rules, watched live. dofile() it from a harness
-- (GUARD_IMG = the image, GUARD_MAP = its ld65 map); every violation is
-- printed once per (kind, pc, address page) as "GUARD kind pc addr", and
-- G.count() says how many there were.
--
--   store    any store into $4000-$BFFF: on the FujiNet cart it is a read,
--            and so maybe a mailbox event
--   arena    a read of $B000-$B7FF by anything but the netcode (the game's
--            moved code and data must never land there), or of the hotspot
--            pages $B500-$B7FF by anything but its MBOX segment
--   claim    the game reading $BFE0-$BFE7 (its records moved to $7FDB)
--   stack    the stack below GUARD_SP (default $0140)
local G = {}
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local prog, cpu = A.prog, A.cpu
local st_pc = cpu.state["CURPC"]
local seen, n = {}, 0
local splow = 0x1FF
local spmin = tonumber(os.getenv("GUARD_SP") or "0x140")

-- our code: segment ranges from the map
local segs = {}
do
  local on = false
  for line in io.lines(os.getenv("GUARD_MAP")) do
    if line:match("^Segment list:") then on = true
    elseif on then
      local name, s, e = line:match("^(%S+)%s+(%x%x%x%x%x%x)%s+(%x%x%x%x%x%x)")
      if name then segs[#segs + 1] = { tonumber(s, 16), tonumber(e, 16), name }
      elseif #segs > 0 and line:match("^%s*$") then break end
    end
  end
end
local function seg_of(pc)
  for _, r in ipairs(segs) do
    if pc >= r[1] and pc <= r[2] then return r[3] end
  end
  return nil
end

local function report(kind, pc, addr)
  local key = kind .. string.format("%04X%02X", pc, addr >> 8)
  if seen[key] then return end
  seen[key] = true
  n = n + 1
  print(string.format("GUARD %s pc=%04X addr=%04X frame=%d", kind, pc, addr, A.frame()))
end

_G.__gw = prog:install_write_tap(0x4000, 0xBFFF, "gw", function(off, data)
  report("store", st_pc.value, off)
end)
_G.__ga = prog:install_read_tap(0xB000, 0xB7FF, "ga", function(off)
  local pc = st_pc.value
  local s = seg_of(pc)
  if off >= 0xB500 then
    if s ~= "MBOX" then report("arena", pc, off) end
  elseif not s or s == "RODATA" or s == "UIDL" then
    report("arena", pc, off)
  end
end)
_G.__gc = prog:install_read_tap(0xBFE0, 0xBFE7, "gc", function(off)
  local pc = st_pc.value
  if pc >= 0x4000 and pc < 0xC000 and not seg_of(pc) then report("claim", pc, off) end
end)
_G.__gs = prog:install_write_tap(0x0100, 0x01FF, "gs", function(off)
  if off < splow then splow = off end
  if off < spmin then report("stack", st_pc.value, off) end
end)

function G.count() return n end
function G.splow() return splow end
return G
