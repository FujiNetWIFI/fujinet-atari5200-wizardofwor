-- pcprobe.lua -- debugging: every 30 frames the PC, RTCLOK, SES_STATE, NMIEN
-- shadow-less facts (VVBLKI/VVBLKD), for PROBE_FRAMES frames.
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local f = 0
A.every_frame(function()
  f = f + 1
  if f % 30 == 0 then
    print(string.format("f%d pc=%04X rt=%02X%02X ses=%02X vblki=%02X%02X vblkd=%02X%02X sp=%02X",
      f, A.pc(), A.rd(1), A.rd(2), A.rd(0x031A), A.rd(0x0203), A.rd(0x0202), A.rd(0x0205), A.rd(0x0204),
      A.cpu.state["SP"].value))
  end
  if f >= tonumber(os.getenv("PROBE_FRAMES") or "900") then A.exit() end
end)
