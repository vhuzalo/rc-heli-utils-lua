local writes = {}
local currentPage = nil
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
  local localPath = string.gsub(path, "^/SCRIPTS/RCHELI/", "sdcard/SCRIPTS/RCHELI/")
  return loadfile(localPath)
end

local allowedTypes = { page = true, label = true, button = true, choice = true, numberEdit = true }
lvgl = {
  clear = function() currentPage = nil end,
  build = function(layout)
    assert(type(layout) == "table" and layout[1].type == "page", "LVGL layout must start with a page")
    currentPage = layout[1]
    for _, child in ipairs(currentPage.children or {}) do
      assert(allowedTypes[child.type], "unsupported LVGL child type: " .. tostring(child.type))
      if child.x then assert(child.x >= 0 and child.x <= LCD_W, "child x outside display") end
      if child.w then assert(child.w > 0 and (child.x or 0) + child.w <= LCD_W, "child width outside display") end
    end
  end,
}

model = { getInfo = function() return { filename = "models/test.yml", name = "Test Heli" } end }
LCD_W, LCD_H = 800, 480
BOLD, MIDSIZE, DBLSIZE = 1, 2, 4
EVT_EXIT_BREAK = 9

local function findChild(childType, text)
  for _, child in ipairs(currentPage.children or {}) do
    if child.type == childType and (text == nil or child.text == text) then return child end
  end
  error("missing " .. childType .. ": " .. tostring(text))
end

local function subtitle()
  return type(currentPage.subtitle) == "function" and currentPage.subtitle() or currentPage.subtitle
end

local function title()
  return type(currentPage.title) == "function" and currentPage.title() or currentPage.title
end

local app = assert(loadfile("sdcard/SCRIPTS/RCHELI/app.lua"))()
app.init()
assert(title() == "RC Heli Utils", "application title did not load")
assert(subtitle() == "<no profile>", "profile should be left aligned in the subtitle row")
assert(#currentPage.children == 3, "main page should contain three touch cards")
assert(findChild("button", "Blade Angle").h == 50, "menu buttons should use Rotorflight height")

findChild("button", "Blade Angle").press()
assert(title() == "RC Heli Utils" and findChild("label", "Blade Angle"), "screen title is missing below app header")
local rotorChoice = findChild("choice")
assert(rotorChoice.get() == 2, "tail rotor should be selected by default")
rotorChoice.set(2)
assert(findChild("label", "Blade Angle"))
local calculateChoice = nil
for _, child in ipairs(currentPage.children or {}) do
  if child.type == "choice" and child.values[1] == "Tip distance" then calculateChoice = child end
end
assert(calculateChoice and calculateChoice.get() == 2, "angle calculation should be selected by default")
local bladeLength = findChild("numberEdit")
bladeLength.set(100)
findChild("button", "Save Tail Angle").press()
assert(findChild("label", "Save Tail Angle"))
findChild("button", "Save").press()
assert(findChild("label", "Saved") and subtitle() == "Test Heli")
assert(writes["/SCRIPTS/RCHELI/profiles.dat"], "tail angle was not saved to the active profile")

currentPage.back()
assert(findChild("label", "Blade Angle"))
currentPage.back()
findChild("button", "Profile").press()
assert(findChild("label", "Edit Profile"))
local presetChoice = findChild("choice")
local expectedPresetName = presetChoice.values[2]
presetChoice.set(2) -- Apply the first bundled preset.
local ratioValues = {}
local staticLabels = {}
for _, child in ipairs(currentPage.children or {}) do
  if child.type == "label" and type(child.text) == "string" then staticLabels[child.text] = true end
  if child.type == "label" and type(child.text) == "function" then
    local value = child.text()
    if string.match(value, "^%d+%.%d+ : 1$") then ratioValues[#ratioValues + 1] = value end
  end
end
assert(staticLabels["Gear ratio"], "profile gear ratio section is missing")
assert(staticLabels["Motor pinion"] and staticLabels["Main gear"], "single-stage gear names are missing")
assert(staticLabels["Front pulley"] and staticLabels["Tail pulley"], "single-stage pulley names are missing")
assert(#ratioValues == 2, "profile main/tail ratio values are missing")
local transmissionChoice = nil
for _, child in ipairs(currentPage.children or {}) do
  if child.type == "choice" and child.values[1] == "Single stage" then transmissionChoice = child end
end
assert(transmissionChoice, "profile transmission choice is missing")
transmissionChoice.set(2)
assert(findChild("label", "Rotorflight values"), "two-stage Rotorflight values are missing")
for _, child in ipairs(currentPage.children or {}) do
  if child.type == "numberEdit" and child.y > transmissionChoice.y then child.set(child.get()) end
end
local rotorflightValueCount = 0
for _, child in ipairs(currentPage.children or {}) do
  if child.type == "label" and type(child.text) == "function" then
    local value = child.text()
    if string.match(value, "^%d+$") then rotorflightValueCount = rotorflightValueCount + 1 end
  end
end
assert(rotorflightValueCount == 4, "two-stage Rotorflight fields are incomplete")
findChild("button", "Save Profile").press()
local savedHeader = subtitle()
assert(savedHeader == expectedPresetName,
  "saved preset profile name was not shown in the top bar")

for _, resolution in ipairs({ { 480, 272 }, { 480, 320 } }) do
  LCD_W, LCD_H = resolution[1], resolution[2]
  local compactApp = assert(loadfile("sdcard/SCRIPTS/RCHELI/app.lua"))()
  compactApp.init()
  assert(title() == "RC Heli Utils", "compact color radio was not accepted")
  assert(#currentPage.children == 3, "compact main page should contain three buttons")
  assert(findChild("button", "Blade Angle").h >= 40, "compact touch target is too short")
  findChild("button", "Blade Angle").press()
  assert(findChild("label", "Blade Angle"), "compact angle screen did not open")
  currentPage.back()
  findChild("button", "Profile").press()
  assert(findChild("label", "Edit Profile"), "compact profile screen did not open")
  assert(findChild("choice").h >= 34, "compact profile control is too short")
end

LCD_W, LCD_H = 320, 240
local incompatibleApp = assert(loadfile("sdcard/SCRIPTS/RCHELI/app.lua"))()
incompatibleApp.init()
assert(findChild("label", "Unsupported radio"), "unsupported resolution was not rejected")

assert(next(writes) ~= nil, "first launch did not create the editable preset catalog")
print("TX15 and TX16S MK1/MK2/MK3 LVGL touch UI smoke tests passed")
