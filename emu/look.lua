-- look.lua -- a quick health check of a netplay build: run LOOK_FRAMES with
-- the stock fuzz schedule, print the mode coverage and the STAT block.
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local F = dofile(os.getenv("WOW_EMU") .. "/fuzzin.lua")
F.cheat_install(A)
local n = tonumber(os.getenv("LOOK_FRAMES") or "3000")
local snaps = {}
for v in string.gmatch(os.getenv("LOOK_SNAPS") or "", "%d+") do snaps[tonumber(v)] = true end
local f, cov = 0, {}
A.every_frame(function()
  f = f + 1
  F.step(A, f)
  local key = string.format("h=%02X%02X dl=%02X%02X 6DA=%02X lvl=%02X BA=%02X", A.rd(0x21), A.rd(0x20),
    A.rd(0x06), A.rd(0x05), A.rd(0x06DA), A.rd(0x06A1), A.rd(0xBA))
  cov[key] = (cov[key] or 0) + 1
  if snaps[f] then A.snap() end
  if f % 600 == 0 then
    local s = {}
    for i = 0, 0x32 do s[#s + 1] = string.format("%02X", A.rd(0x0300 + i)) end
    print(string.format("F%d STAT %s", f, table.concat(s, " ")))
  end
  if f >= n then
    local ks = {}
    for k in pairs(cov) do ks[#ks + 1] = k end
    table.sort(ks)
    for _, k in ipairs(ks) do print(string.format("COV %s %d", k, cov[k])) end
    A.exit()
  end
end)
