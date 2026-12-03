-- keys.lua -- the key-rules test's recorder (a KEYTEST build: SOLO, a
-- scripted key sequence for each seat). Logs, by tick: the game starting
-- (its restart code $85A7), the title ($838A), PAUSE ($84) changes, and the
-- lives/players settings when the game starts.
local A = dofile(os.getenv("WOW_EMU") .. "/a52.lua")
local function tick() return A.rd(0x0305) + 256 * A.rd(0x0306) end
local quiet = false
_G.__k1 = A.prog:install_read_tap(0x85A8, 0x85A8, "start", function()
  print(string.format("K %d START lives %d players %d", tick(), A.rd(0x81), A.rd(0x82)))
end)
_G.__k2 = A.prog:install_read_tap(0x838B, 0x838B, "title", function()
  print(string.format("K %d TITLE", tick()))
end)
local lastp = 0
local f = 0
A.every_frame(function()
  f = f + 1
  local p = A.rd(0x84)
  if p ~= lastp then
    print(string.format("K %d PAUSE %d", tick(), p))
    lastp = p
  end
  if tick() > 2400 then
    print(string.format("K %d END players %d", tick(), A.rd(0x82)))
    A.exit()
  end
end)
