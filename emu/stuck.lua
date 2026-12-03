-- stuck.lua -- debugging: from STUCK_FROM frames on, every 120 frames the
-- game's state cells and where main parks.
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local from = tonumber(os.getenv("STUCK_FROM") or "9000")
local f = 0
A.every_frame(function()
  f = f + 1
  if f >= from and f % 120 == 0 then
    local s = {}
    for _, a in ipairs({0x06F8, 0x06DA, 0xE2, 0xE3, 0xE4, 0x84, 0x83, 0x85, 0x86, 0x06CA, 0x06CB,
                        0x0667, 0x0668, 0x0669, 0x066A, 0x067D, 0x0680, 0x068F, 0xBA, 0x06F1}) do
      s[#s + 1] = string.format("%04X=%02X", a, A.rd(a))
    end
    print(string.format("f%d tick %d park %02X%02X %s", f, A.rd(0x305) + 256 * A.rd(0x306),
      A.rd(0x0332), A.rd(0x0331), table.concat(s, " ")))
  end
  if f >= from + 1200 then A.exit() end
end)
