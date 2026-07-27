local ROOT = "/SCRIPTS/RCHELI/"

local function loadModule(path)
  local chunk = loadScript(ROOT .. path)
  if not chunk then error("Cannot load " .. path) end
  return chunk()
end

local angle = loadModule("lib/angle.lua")
local gear = loadModule("lib/gear.lua")
local codec = loadModule("lib/codec.lua")
local storage = loadModule("lib/storage.lua")
local catalog = loadModule("lib/catalog.lua")

local PROFILE_PATH = ROOT .. "profiles.dat"
local PRESET_PATH = ROOT .. "presets.dat"
local VERSION_PATH = ROOT .. "VERSION"
local MAX_CHARS = 35
local VISIBLE_ROWS = 5

local state = {
  exit = false,
  version = "dev",
  profiles = {},
  presets = {},
  profile = nil,
  profileSaved = false,
  presetCatalog = {},
  presetOverrides = {},
  activePreset = nil,
  activePresetIndex = 0,
  profileWork = nil,
  presetIndex = 0,
  angle = { rotor = "tail", mode = "distance", bladeLengthMm = 0, input = 0 },
  saveAngle = nil,
  screen = nil,
}

local showMain, showAngle, showProfile, showAbout, showSaveAngle, showMessage

local function findPresetIndex(id)
  if not id then return 0 end
  for index, entry in ipairs(state.presetCatalog) do
    if entry.id == id then return index end
  end
  return 0
end

local function loadPreset(index)
  if index == 0 then return nil end
  if state.activePresetIndex == index then return state.activePreset end
  local entry = state.presetCatalog[index]
  if not entry then return nil end
  collectgarbage("collect")
  local presets = loadModule("presets/bw" .. entry.chunk .. ".lua")
  local preset = presets[entry.item]
  local override = state.presetOverrides[preset.id]
  if override then
    preset.tailCwAngleDeg = override.tailCwAngleDeg
    preset.tailCcwAngleDeg = override.tailCcwAngleDeg
  end
  state.activePresetIndex = index
  state.activePreset = preset
  presets = nil
  collectgarbage("collect")
  return preset
end

local function cloneArray(source)
  local result = {}
  for index, value in ipairs(source or {}) do result[index] = value end
  return result
end

local function cloneProfile(source)
  return {
    modelKey = source.modelKey,
    modelName = source.modelName,
    presetId = source.presetId,
    unit = source.unit or "metric",
    mainBladeLengthMm = source.mainBladeLengthMm,
    tailBladeLengthMm = source.tailBladeLengthMm,
    tailCwAngleDeg = source.tailCwAngleDeg,
    tailCcwAngleDeg = source.tailCcwAngleDeg,
    gearType = source.gearType or "singleStage",
    gearOptionIndex = source.gearOptionIndex or 1,
    teeth = cloneArray(source.teeth),
  }
end

local function currentModel()
  local info = model and model.getInfo and model.getInfo() or {}
  local name = info.name or "Current model"
  return info.filename or name, name
end

local function emptyProfile(key, name)
  return {
    modelKey = key, modelName = name, unit = "metric",
    gearType = "singleStage", gearOptionIndex = 1, teeth = {},
  }
end

local function writeProfiles()
  state.profiles[state.profile.modelKey] = state.profile
  local ok, err = storage.write(PROFILE_PATH, codec.encodeProfiles(state.profiles))
  if ok then state.profileSaved = true end
  return ok, err
end

local function writeCatalog()
  local records = {}
  for _, entry in ipairs(state.presetCatalog) do
    local override = state.presetOverrides[entry.id]
    if override then records[#records + 1] = override end
  end
  return storage.write(PRESET_PATH, codec.encodeCatalog(records, state.version))
end

local function profileName()
  if not state.profileSaved then return "<no profile>" end
  local index = findPresetIndex(state.profile.presetId)
  return index > 0 and state.presetCatalog[index].name or state.profile.modelName or "<no profile>"
end

local function trim(text, limit)
  text = tostring(text or "")
  if #text <= limit then return text end
  return string.sub(text, 1, limit - 1) .. "~"
end

local function itemValue(item)
  if not item.value then return "" end
  return tostring(type(item.value) == "function" and item.value() or item.value)
end

local function rowText(item, selected, editing)
  local prefix = selected and (editing and "*" or ">") or " "
  local label = tostring(item.label or "")
  local value = itemValue(item)
  if value == "" then return trim(prefix .. label, MAX_CHARS) end
  local available = MAX_CHARS - #prefix - #value - 1
  if available < 5 then
    value = trim(value, math.max(5, MAX_CHARS - #prefix - 6))
    available = MAX_CHARS - #prefix - #value - 1
  end
  return prefix .. trim(label, available) .. string.rep(" ", math.max(1, MAX_CHARS - #prefix - math.min(#label, available) - #value)) .. value
end

local function setScreen(title, items, back, selected)
  local selection = math.max(1, math.min(selected or 1, math.max(1, #items)))
  state.screen = { title = title, items = items, back = back, selected = selection, offset = 1, editing = false }
end

local function action(label, press, value)
  return { label = label, press = press, value = value }
end

local function choice(label, values, get, set, rebuild)
  return {
    label = label,
    value = function() return values[get()] or "?" end,
    adjust = function(delta)
      local current = get()
      local nextValue = math.max(1, math.min(#values, current + delta))
      if nextValue ~= current then
        set(nextValue)
        if rebuild then
          rebuild()
          if state.screen then state.screen.editing = true end
        end
      end
    end,
  }
end

local function numberItem(label, get, set, display, step, minimum, maximum)
  return {
    label = label,
    value = function() return display(get()) end,
    adjust = function(delta)
      local value = get() + delta * step
      value = math.max(minimum, math.min(maximum, value))
      set(value)
    end,
  }
end

local function eventMatches(event, names)
  for _, name in ipairs(names) do
    local value = rawget(_G, name)
    if value ~= nil and event == value then return true end
  end
  return false
end

local function render()
  local screen = state.screen
  if not screen then return end
  lcd.clear()
  lcd.drawText(0, 0, trim("RC Heli Utils  " .. profileName(), MAX_CHARS), BOLD or 0)
  lcd.drawText(0, 9, trim(screen.title, MAX_CHARS), 0)

  if screen.selected < screen.offset then screen.offset = screen.selected end
  if screen.selected >= screen.offset + VISIBLE_ROWS then screen.offset = screen.selected - VISIBLE_ROWS + 1 end
  for row = 1, VISIBLE_ROWS do
    local index = screen.offset + row - 1
    local item = screen.items[index]
    if item then
      local selected = index == screen.selected
      lcd.drawText(0, 18 + (row - 1) * 9, rowText(item, selected, screen.editing), selected and (INVERS or 0) or 0)
    end
  end
end

showMessage = function(title, message, back)
  setScreen(title, {
    action(trim(message, MAX_CHARS), back),
    action("OK", back),
  }, back)
end

local function lengthText(profile, value)
  if profile.unit == "imperial" then return string.format("%.2f in", (value or 0) / 25.4) end
  return string.format("%d mm", math.floor((value or 0) + 0.5))
end

local function lengthStep(profile)
  return profile.unit == "imperial" and 2.54 or 1
end

local function angleResult()
  local data = state.angle
  if data.mode == "angle" then
    local distance, err = angle.distanceFromAngle(data.bladeLengthMm, data.input, data.rotor)
    return data.input and math.abs(data.input) or nil, distance, err
  end
  local calculated, err = angle.angleFromDistance(data.bladeLengthMm, data.input, data.rotor)
  return calculated, data.input, err
end

showAngle = function(reset, selected)
  if reset ~= false then
    state.angle = {
      rotor = "tail", mode = "distance",
      bladeLengthMm = state.profile.tailBladeLengthMm or 0, input = 0,
    }
  end
  local data = state.angle
  local items = {}
  items[#items + 1] = choice("Rotor", { "Main", "Tail" },
    function() return data.rotor == "main" and 1 or 2 end,
    function(value)
      data.rotor = value == 1 and "main" or "tail"
      data.bladeLengthMm = data.rotor == "main" and (state.profile.mainBladeLengthMm or 0) or (state.profile.tailBladeLengthMm or 0)
    end, function() showAngle(false, 1) end)
  items[#items + 1] = choice("Calculate", { "Distance", "Angle" },
    function() return data.mode == "angle" and 1 or 2 end,
    function(value) data.mode = value == 1 and "angle" or "distance"; data.input = data.mode == "angle" and 12 or 0 end,
    function() showAngle(false, 2) end)
  items[#items + 1] = numberItem("Blade length",
    function() return data.bladeLengthMm end, function(value) data.bladeLengthMm = value end,
    function(value) return lengthText(state.profile, value) end, lengthStep(state.profile), 0, 4000)
  if data.mode == "angle" then
    items[#items + 1] = numberItem("Angle", function() return data.input end, function(value) data.input = value end,
      function(value) return string.format("%.1f deg", value) end, 0.5, 0, data.rotor == "main" and 25 or 90)
  else
    items[#items + 1] = numberItem("Tip distance", function() return data.input end, function(value) data.input = value end,
      function(value) return lengthText(state.profile, value) end, lengthStep(state.profile), 0, 8000)
  end
  items[#items + 1] = action("Result", nil, function()
    local resultAngle, resultDistance, err = angleResult()
    if err then return "Invalid" end
    return data.mode == "angle" and lengthText(state.profile, resultDistance) or string.format("%.2f deg", resultAngle)
  end)
  if data.rotor == "tail" then
    items[#items + 1] = action("Save tail angle", function()
      local resultAngle, _, err = angleResult()
      if err then showMessage("Invalid result", err, function() showAngle(false, 5) end); return end
      state.saveAngle = { direction = "CW", target = "Profile", alsoProfile = true, value = resultAngle }
      showSaveAngle()
    end)
  end
  setScreen("Blade Angle", items, showMain, selected)
end

local function commitTailAngle()
  local data = state.saveAngle
  local field = data.direction == "CW" and "tailCwAngleDeg" or "tailCcwAngleDeg"
  if data.target == "Preset" then
    local presetIndex = findPresetIndex(state.profile.presetId)
    local preset = loadPreset(presetIndex)
    if not preset then showMessage("Save failed", "Profile has no preset", showSaveAngle); return end
    preset[field] = data.value
    local entry = state.presetCatalog[presetIndex]
    local override = state.presetOverrides[preset.id] or {
      id = preset.id, brand = entry.brand, model = entry.model, variant = entry.variant,
    }
    override[field] = data.value
    state.presetOverrides[preset.id] = override
    local ok, err = writeCatalog()
    if not ok then showMessage("Save failed", err, showSaveAngle); return end
    if data.alsoProfile then state.profile[field] = data.value end
  else
    state.profile[field] = data.value
  end
  if data.target == "Profile" or data.alsoProfile then
    local ok, err = writeProfiles()
    if not ok then showMessage("Save failed", err, showSaveAngle); return end
  end
  showMessage("Saved", data.direction .. " tail limit saved", function() showAngle(false, 5) end)
end

showSaveAngle = function(selected)
  local data = state.saveAngle
  local targets = state.profile.presetId and { "Profile", "Preset" } or { "Profile" }
  local items = {
    action("Measured", nil, string.format("%.2f deg", data.value)),
    choice("Direction", { "CW", "CCW" }, function() return data.direction == "CW" and 1 or 2 end,
      function(value) data.direction = value == 1 and "CW" or "CCW" end),
    choice("Save to", targets, function() return data.target == "Preset" and 2 or 1 end,
      function(value) data.target = value == 2 and "Preset" or "Profile" end,
      function() showSaveAngle(3) end),
  }
  if data.target == "Preset" then
    items[#items + 1] = choice("Update profile", { "Yes", "No" }, function() return data.alsoProfile and 1 or 2 end,
      function(value) data.alsoProfile = value == 1 end)
  end
  items[#items + 1] = action("Save", commitTailAngle)
  items[#items + 1] = action("Cancel", function() showAngle(false, 5) end)
  setScreen("Save Tail Angle", items, function() showAngle(false, 5) end, selected)
end

local transmissionNames = { "Single stage", "Two-stage T1", "Two-stage T2", "Two-stage T3" }

local function gearFieldLabel(gearType, index)
  if gearType == "singleStage" then
    return ({ "Motor pinion", "Main gear", "Front pulley", "Tail pulley" })[index]
  end
  return "Z" .. index
end

showProfile = function(reset, selected)
  if reset ~= false then
    state.profileWork = cloneProfile(state.profile)
    state.presetIndex = findPresetIndex(state.profileWork.presetId)
  end
  local profile = state.profileWork
  local preset = loadPreset(state.presetIndex)
  local presetNames = { "Manual" }
  for _, entry in ipairs(state.presetCatalog) do presetNames[#presetNames + 1] = entry.name end
  local items = {}
  items[#items + 1] = choice("Preset", presetNames, function() return state.presetIndex + 1 end,
    function(value)
      state.presetIndex = value - 1
      local chosen = loadPreset(state.presetIndex)
      if chosen then catalog.applyPreset(profile, chosen) else profile.presetId = nil end
    end, function() showProfile(false, 1) end)

  local gearOptions = { "Manual" }
  if preset and #preset.gearOptions > 0 then
    gearOptions = {}
    for _, option in ipairs(preset.gearOptions) do gearOptions[#gearOptions + 1] = option.label end
  end
  items[#items + 1] = choice("Gear option", gearOptions, function() return preset and profile.gearOptionIndex or 1 end,
    function(value)
      if preset and preset.gearOptions[value] then
        profile.gearOptionIndex = value
        profile.teeth = cloneArray(preset.gearOptions[value].teeth)
      end
    end)
  items[#items + 1] = choice("Units", { "Millimeters", "Inches" }, function() return profile.unit == "imperial" and 2 or 1 end,
    function(value) profile.unit = value == 2 and "imperial" or "metric" end,
    function() showProfile(false, 3) end)
  items[#items + 1] = numberItem("Main blade", function() return profile.mainBladeLengthMm or 0 end,
    function(value) profile.mainBladeLengthMm = value end, function(value) return lengthText(profile, value) end, lengthStep(profile), 0, 4000)
  items[#items + 1] = numberItem("Tail blade", function() return profile.tailBladeLengthMm or 0 end,
    function(value) profile.tailBladeLengthMm = value end, function(value) return lengthText(profile, value) end, lengthStep(profile), 0, 1000)
  items[#items + 1] = numberItem("Tail CW", function() return profile.tailCwAngleDeg or 0 end,
    function(value) profile.tailCwAngleDeg = value == 0 and nil or value end,
    function(value) return value == 0 and "Not set" or string.format("%.1f deg", value) end, 0.5, 0, 90)
  items[#items + 1] = numberItem("Tail CCW", function() return profile.tailCcwAngleDeg or 0 end,
    function(value) profile.tailCcwAngleDeg = value == 0 and nil or value end,
    function(value) return value == 0 and "Not set" or string.format("%.1f deg", value) end, 0.5, 0, 90)
  items[#items + 1] = choice("Transmission", transmissionNames, function()
      for index, value in ipairs(gear.types) do if value == profile.gearType then return index end end
      return 1
    end, function(value) profile.gearType = gear.types[value] end, function() showProfile(false, 8) end)
  for index = 1, gear.requiredCount(profile.gearType) do
    local toothIndex = index
    items[#items + 1] = numberItem(gearFieldLabel(profile.gearType, index), function() return profile.teeth[toothIndex] or 1 end,
      function(value) profile.teeth[toothIndex] = value end, function(value) return tostring(value) .. "T" end, 1, 1, 999)
  end
  if profile.gearType ~= "singleStage" then
    items[#items + 1] = action("Rotorflight values", nil, function() return "" end)
    local rotorflightFields = {
      { "Motor pinion", "motorPinion" },
      { "Main gear", "mainGear" },
      { "Front pulley", "frontPulley" },
      { "Tail pulley", "tailPulley" },
    }
    for _, field in ipairs(rotorflightFields) do
      local resultKey = field[2]
      items[#items + 1] = action(field[1], nil, function()
        local result = gear.calculate(profile.gearType, profile.teeth)
        return result and tostring(result[resultKey]) or "N/A"
      end)
    end
  end
  items[#items + 1] = action("Main ratio", nil, function()
    local result = gear.calculate(profile.gearType, profile.teeth)
    return result and string.format("%.3f:1", result.mainRatio) or "N/A"
  end)
  items[#items + 1] = action("Tail ratio", nil, function()
    local result = gear.calculate(profile.gearType, profile.teeth)
    return result and string.format("%.3f:1", result.tailRatio) or "N/A"
  end)
  items[#items + 1] = action("Save profile", function()
    state.profile = cloneProfile(profile)
    local ok, err = writeProfiles()
    if not ok then showMessage("Save failed", err, function() showProfile(false) end); return end
    showMessage("Profile saved", state.profile.modelName, showMain)
  end)
  items[#items + 1] = action("Cancel", showMain)
  setScreen("Profile", items, showMain, selected)
end

showAbout = function()
  setScreen("About", {
    action("Version", nil, state.version),
    action("Radio", nil, "X9D+ 2019"),
    action("Display", nil, LCD_W .. "x" .. LCD_H),
    action("EdgeTX", nil, "2.11+"),
    action("Presets", nil, tostring(#state.presetCatalog)),
    action("License", nil, "MIT"),
  }, showMain)
end

showMain = function()
  setScreen("Main Menu", {
    action("Blade Angle", showAngle),
    action("Profile", showProfile),
    action("About", showAbout),
    action("Exit", function() state.exit = true end),
  }, function() state.exit = true end)
end

local function initData()
  local warning = nil
  local version = storage.read(VERSION_PATH)
  if type(version) == "string" then state.version = string.gsub(version, "%s+", "") end
  local profileContent = storage.read(PROFILE_PATH)
  if profileContent then
    local decoded, err = codec.decodeProfiles(profileContent)
    state.profiles = decoded or {}
    if err then warning = err end
  end
  local saved, savedVersion = {}, nil
  local catalogContent = storage.read(PRESET_PATH)
  local valid = true
  if catalogContent then
    local err
    saved, savedVersion, err = codec.decodeCatalogOverrides(catalogContent)
    if err then warning = err; valid = false end
  end
  collectgarbage("collect")
  state.presetCatalog = loadModule("presets/bwindex.lua")
  state.presetOverrides = saved
  if valid and (not catalogContent or savedVersion ~= state.version) then
    local ok, err = writeCatalog()
    if not ok then warning = err end
  end
  local key, name = currentModel()
  state.profileSaved = state.profiles[key] ~= nil
  state.profile = state.profiles[key] or emptyProfile(key, name)
  state.profile.modelName = name
  return warning
end

local function init()
  local warning = initData()
  if LCD_W ~= 212 or LCD_H ~= 64 then
    showMessage("Unsupported display", LCD_W .. "x" .. LCD_H, function() state.exit = true end)
  elseif warning then
    showMessage("Data warning", warning, showMain)
  else
    showMain()
  end
end

local function run(event)
  if state.exit then return 1 end
  local screen = state.screen
  if screen and (event == 4100 or eventMatches(event, {
    "EVT_VIRTUAL_NEXT", "EVT_VIRTUAL_NEXT_REPT",
    "EVT_VIRTUAL_INC", "EVT_VIRTUAL_INC_REPT",
    "EVT_ROT_RIGHT", "EVT_PLUS_FIRST", "EVT_PLUS_REPT", "EVT_PLUS_BREAK",
    "EVT_RIGHT_FIRST", "EVT_DOWN_FIRST",
  })) then
    if screen.editing and screen.items[screen.selected].adjust then
      screen.items[screen.selected].adjust(1)
    else
      screen.selected = math.min(#screen.items, screen.selected + 1)
    end
  elseif screen and (event == 4099 or eventMatches(event, {
    "EVT_VIRTUAL_PREV", "EVT_VIRTUAL_PREV_REPT",
    "EVT_VIRTUAL_DEC", "EVT_VIRTUAL_DEC_REPT",
    "EVT_ROT_LEFT", "EVT_MINUS_FIRST", "EVT_MINUS_REPT", "EVT_MINUS_BREAK",
    "EVT_LEFT_FIRST", "EVT_UP_FIRST",
  })) then
    if screen.editing and screen.items[screen.selected].adjust then
      screen.items[screen.selected].adjust(-1)
    else
      screen.selected = math.max(1, screen.selected - 1)
    end
  elseif screen and (event == 34 or eventMatches(event, { "EVT_VIRTUAL_ENTER", "EVT_ENTER_BREAK" })) then
    local item = screen.items[screen.selected]
    if item.adjust then
      screen.editing = not screen.editing
    elseif item.press then
      item.press()
    end
  elseif screen and (event == 33 or eventMatches(event, { "EVT_VIRTUAL_EXIT", "EVT_EXIT_BREAK" })) then
    if screen.editing then screen.editing = false elseif screen.back then screen.back() end
  end
  render()
  return state.exit and 1 or 0
end

return { init = init, run = run }
