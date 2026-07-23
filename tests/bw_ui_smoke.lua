local writes = {}
local lines = {}
local mockStorage = {
  read = function(path)
    if string.match(path, "VERSION$") then return "0.1.0\n" end
    return nil, "missing"
  end,
  write = function(path, content)
    writes[path] = content
    return true
  end,
}

function loadScript(path)
  if string.match(path, "lib/storage.lua$") then return function() return mockStorage end end
  local localPath = string.gsub(path, "^/SCRIPTS/", "sdcard/SCRIPTS/")
  return loadfile(localPath)
end

lcd = {
  clear = function() lines = {} end,
  drawText = function(_, y, text)
    assert(#text <= 35, "monochrome line exceeds 212px text budget: " .. text)
    lines[y] = text
  end,
}

local function screenContains(pattern)
  for _, text in pairs(lines) do
    if string.find(text, pattern, 1, true) then return true end
  end
  return false
end

model = { getInfo = function() return { filename = "models/x9d.yml", name = "X9D Heli" } end }
LCD_W, LCD_H = 212, 64
BOLD, INVERS = 1, 2
EVT_VIRTUAL_NEXT, EVT_VIRTUAL_PREV, EVT_VIRTUAL_ENTER, EVT_VIRTUAL_EXIT = 10, 11, 12, 13
EVT_VIRTUAL_INC, EVT_VIRTUAL_DEC = 14, 15

local launcher = assert(loadfile("sdcard/SCRIPTS/TOOLS/RCHELI.lua"))()
assert(launcher.run() == "/SCRIPTS/RCHELI/tool.lua", "TOOLS launcher did not return the one-time script")
local tool = assert(loadScript(launcher.run()))()
assert(tool.useLvgl == false, "212x64 loader must disable LVGL")
tool.init()
tool.run(0)
assert(screenContains("RC Heli Utils"), "monochrome application header is missing")
assert(screenContains("Main Menu"), "monochrome main menu did not open")
assert(screenContains("Blade Angle"), "monochrome blade angle action is missing")

-- Some X9D EdgeTX builds report the encoder as INC/DEC even while navigating.
tool.run(EVT_VIRTUAL_INC)
assert(screenContains(">Profile"), "X9D INC event did not move menu selection")
tool.run(EVT_VIRTUAL_DEC)
assert(screenContains(">Blade Angle"), "X9D DEC event did not move menu selection")

tool.run(4100)
assert(screenContains(">Profile"), "raw X9D clockwise event did not move menu selection")
tool.run(4099)
assert(screenContains(">Blade Angle"), "raw X9D counter-clockwise event did not move menu selection")

tool.run(34)
assert(screenContains("Blade Angle"), "monochrome angle screen did not open")
assert(screenContains("Tail"), "tail rotor should be selected by default")

-- Select Blade length, enter edit mode, and increase it from zero.
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)

-- Set a tip distance, then select Save tail angle.
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)
assert(screenContains("Save Tail Angle"), "tail angle save screen did not open")

-- Measured, Direction, Save to, Save.
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)
assert(writes["/SCRIPTS/RCHELI/profiles.dat"], "tail angle was not written on monochrome radio")
assert(screenContains("Saved"), "monochrome save confirmation is missing")

-- Return to calculator, then main menu, and open the profile editor.
tool.run(EVT_VIRTUAL_EXIT)
tool.run(EVT_VIRTUAL_EXIT)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)
assert(screenContains("Profile"), "monochrome profile editor did not open")
assert(screenContains("Preset"), "monochrome profile preset field is missing")

-- Enter preset editing and reach the first bundled preset, proving split chunks loaded.
tool.run(EVT_VIRTUAL_ENTER)
tool.run(EVT_VIRTUAL_NEXT)
tool.run(EVT_VIRTUAL_ENTER)
assert(not screenContains("Manual"), "split monochrome preset catalog was not available")

-- Scroll through every profile field to exercise the 212x64 list viewport.
for _ = 1, 14 do tool.run(EVT_VIRTUAL_NEXT) end
assert(screenContains("Save profile"), "monochrome profile list did not reach Save profile")
tool.run(EVT_VIRTUAL_ENTER)
assert(screenContains("Profile saved"), "monochrome profile confirmation is missing")

assert(writes["/SCRIPTS/RCHELI/presets.dat"], "editable preset catalog was not initialized")
print("Taranis X9D+ 2019 monochrome UI smoke tests passed")
