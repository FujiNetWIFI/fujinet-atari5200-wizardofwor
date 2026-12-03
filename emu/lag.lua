-- lag.lua -- the interception proof's run: on the title, START at a fixed
-- frame, then (in the dungeon) fire at a fixed frame. Logs the tick each
-- went down and the tick the game answered: START -> the game starts
-- (the mode's VBI leaves the title's $850E); fire -> player 0's bullet
-- flies (its direction cell $D0 leaves 0).
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local function tick() return A.rd(0x0305) + 256 * A.rd(0x0306) end
local frames, kt, ft, kdone, fdone = 0, nil, nil, false, false
A.every_frame(function()
  frames = frames + 1
  if frames == 300 then A.key("start", true); kt = tick() end
  if frames == 306 then A.key("start", false) end
  if kt and not kdone and A.rd(0x20) ~= 0x0E then
    print(string.format("LAG start press %d answer %d delta %d", kt, tick(), tick() - kt))
    kdone = true
  end
  if frames == 1400 then A.stick(1, 0x72, 0x10); ft = tick() end
  if frames == 1440 then A.stick(1) end
  if ft and not fdone and A.rd(0xAD) == 2 then
    print(string.format("LAG stick press %d answer %d delta %d", ft, tick(), tick() - ft))
    fdone = true
  end
  if frames == 1800 then
    if not kdone then print("LAG start no answer") end
    if not fdone then print("LAG stick no answer") end
    A.exit()
  end
end)
