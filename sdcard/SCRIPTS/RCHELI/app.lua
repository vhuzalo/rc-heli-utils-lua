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
local defaultPresets = loadModule("presets/defaults.lua")

local PROFILE_PATH = ROOT .. "profiles.dat"
local PRESET_PATH = ROOT .. "presets.dat"
local VERSION_PATH = ROOT .. "VERSION"

local state = {
  exit = false,
  version = "dev",
  profiles = {},
  presets = {},
  profile = nil,
  profileSaved = false,
  profileWork = nil,
  presetIndex = 0,
  angle = { rotor = "tail", mode = "distance", bladeLengthMm = 0, input = 0 },
  saveAngle = { direction = "CW", target = "Profile", alsoProfile = true, value = nil },
  back = nil,
}

local showMain, showAngle, showProfile, showAbout, showSaveAngle, showMessage

local function supportedDisplay()
  return (LCD_W == 800 and LCD_H == 480)
    or (LCD_W == 480 and LCD_H == 320)
    or (LCD_W == 480 and LCD_H == 272)
end

local function compactDisplay()
  return LCD_W == 480 and (LCD_H == 320 or LCD_H == 272)
end

local function scaleCoordinate(value, scale)
  return math.floor(value * scale + 0.5)
end

local function adaptChildren(children)
  if LCD_W >= 800 then return end
  local scale = LCD_W / 800
  for _, child in ipairs(children) do
    if child.x then child.x = scaleCoordinate(child.x, scale) end
    if child.y then child.y = scaleCoordinate(child.y, scale) end
    if child.w then child.w = scaleCoordinate(child.w, scale) end
    if child.h then
      child.h = scaleCoordinate(child.h, scale)
      if compactDisplay() and child.type == "button" and child.h < 40 then child.h = 40 end
      if compactDisplay() and (child.type == "choice" or child.type == "numberEdit") and child.h < 34 then child.h = 34 end
    end
  end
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
    modelKey = key,
    modelName = name,
    unit = "metric",
    gearType = "singleStage",
    gearOptionIndex = 1,
    teeth = {},
  }
end

local function writeProfiles()
  state.profiles[state.profile.modelKey] = state.profile
  local ok, err = storage.write(PROFILE_PATH, codec.encodeProfiles(state.profiles))
  if ok then state.profileSaved = true end
  return ok, err
end

local function writeCatalog()
  return storage.write(PRESET_PATH, codec.encodeCatalog(catalog.toRecords(state.presets), state.version))
end

local function findPresetIndex(id)
  local _, index = catalog.findById(state.presets, id)
  return index or 0
end

local function presetName(preset)
  local variant = preset.variant ~= "" and (" " .. preset.variant) or ""
  return preset.brand .. " " .. preset.model .. variant
end

local function profileDisplayName()
  if not state.profileSaved then return "<no profile>" end
  local preset = catalog.findById(state.presets, state.profile.presetId)
  if preset then return presetName(preset) end
  return state.profile.modelName or "<no profile>"
end

local function headerProfile()
  return function()
    local name = profileDisplayName()
    local limit = compactDisplay() and 28 or 45
    if #name > limit then name = string.sub(name, 1, limit - 1) .. "~" end
    return name
  end
end

local function transmissionLabel(value)
  local labels = {
    singleStage = "Single stage",
    twoStageType1 = "Two stage - Type 1",
    twoStageType2 = "Two stage - Type 2",
    twoStageType3 = "Two stage - Type 3",
  }
  return labels[value] or value
end

local function gearFieldLabel(gearType, index)
  if gearType == "singleStage" then
    local labels = { "Motor pinion", "Main gear", "Front pulley", "Tail pulley" }
    return labels[index]
  end
  return "Z" .. index
end

local function page(title, children, back)
  state.back = back
  if title ~= "Main Menu" then
    for _, child in ipairs(children) do
      if child.y then child.y = child.y + 42 end
    end
    for index = #children, 1, -1 do children[index + 1] = children[index] end
    children[1] = {
      type = "label", x = 25, y = 5, w = 730, text = title, font = MIDSIZE or 0,
    }
  end
  adaptChildren(children)
  lvgl.clear()
  lvgl.build({ {
    type = "page",
    title = "RC Heli Utils",
    subtitle = headerProfile(),
    back = back,
    children = children,
  } })
end

local function addLabel(children, x, y, text, width, font)
  children[#children + 1] = {
    type = "label", x = x, y = y, w = width, text = text, font = font or 0,
  }
end

local function addChoice(children, label, y, values, get, set)
  addLabel(children, 25, y + 10, label, 250, BOLD or 0)
  children[#children + 1] = {
    type = "choice", x = 285, y = y, w = 470, h = 48,
    values = values, get = get, set = set,
  }
end

local function addNumber(children, label, y, get, set, display, minimum, maximum)
  addLabel(children, 25, y + 10, label, 250, BOLD or 0)
  children[#children + 1] = {
    type = "numberEdit", x = 285, y = y, w = 220, h = 48,
    get = get, set = set, display = display, min = minimum, max = maximum,
  }
end

local function unitName(profile)
  return profile.unit == "imperial" and "in" or "mm"
end

local function lengthEditorValue(profile, millimeters)
  if profile.unit == "imperial" then return math.floor(angle.mmToInches(millimeters or 0) * 100 + 0.5) end
  return math.floor((millimeters or 0) + 0.5)
end

local function lengthFromEditor(profile, value)
  if profile.unit == "imperial" then return angle.inchesToMm(value / 100) end
  return value
end

local function displayLengthEditor(profile, value)
  if profile.unit == "imperial" then return string.format("%.2f in", value / 100) end
  return string.format("%d mm", value)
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

showMessage = function(title, text, back)
  local children = {}
  addLabel(children, 50, 60, text, 700, MIDSIZE or 0)
  children[#children + 1] = {
    type = "button", x = 320, y = 220, w = 160, h = 40, text = "OK",
    press = back,
  }
  page(title, children, back)
end

local function showUnsupported()
  local children = {}
  addLabel(children, 70, 70, "Unsupported display resolution", 660, MIDSIZE or 0)
  addLabel(children, 70, 130, "Supported: 800x480, 480x320, 480x272", 660)
  addLabel(children, 70, 180, "Detected: " .. LCD_W .. " x " .. LCD_H, 660)
  children[#children + 1] = {
    type = "button", x = 320, y = 270, w = 160, h = 40, text = "Exit",
    press = function() state.exit = true end,
  }
  page("Unsupported radio", children, function() state.exit = true end)
end

showMain = function()
  local children = {}
  local items = {
    { "Blade Angle", showAngle },
    { "Profile", showProfile },
    { "About", showAbout },
  }
  local positions = { { 10, 25 }, { 273, 25 }, { 536, 25 } }
  for index, item in ipairs(items) do
    local position = positions[index]
    children[#children + 1] = {
      type = "button", x = position[1], y = position[2], w = 254, h = 50,
      text = item[1], press = item[2],
    }
  end
  page("Main Menu", children, function() state.exit = true end)
end

showAngle = function(reset)
  if reset ~= false then
    state.angle = {
      rotor = "tail",
      mode = "distance",
      bladeLengthMm = state.profile.tailBladeLengthMm or 0,
      input = 0,
    }
  end

  local data = state.angle
  local children = {}
  addChoice(children, "Rotor", 15, { "Main rotor", "Tail rotor" },
    function() return data.rotor == "main" and 1 or 2 end,
    function(value)
      data.rotor = value == 1 and "main" or "tail"
      data.bladeLengthMm = data.rotor == "main" and (state.profile.mainBladeLengthMm or 0) or (state.profile.tailBladeLengthMm or 0)
      showAngle(false)
    end)
  addChoice(children, "Calculate", 75, { "Tip distance", "Angle" },
    function() return data.mode == "angle" and 1 or 2 end,
    function(value)
      data.mode = value == 1 and "angle" or "distance"
      data.input = data.mode == "angle" and 12 or 0
      showAngle(false)
    end)
  addNumber(children, "Blade length", 135,
    function() return lengthEditorValue(state.profile, data.bladeLengthMm) end,
    function(value) data.bladeLengthMm = lengthFromEditor(state.profile, value) end,
    function(value) return displayLengthEditor(state.profile, value) end,
    0, state.profile.unit == "imperial" and 8000 or 2000)

  if data.mode == "angle" then
    addNumber(children, "Angle", 195,
      function() return math.floor(data.input * 10 + 0.5) end,
      function(value) data.input = value / 10 end,
      function(value) return string.format("%.1f deg", value / 10) end,
      0, data.rotor == "main" and 250 or 900)
  else
    addNumber(children, "Tip distance", 195,
      function() return lengthEditorValue(state.profile, data.input) end,
      function(value) data.input = lengthFromEditor(state.profile, value) end,
      function(value) return displayLengthEditor(state.profile, value) end,
      0, state.profile.unit == "imperial" and 16000 or 4000)
  end

  addLabel(children, 25, 275, "Result", 250, BOLD or 0)
  addLabel(children, 285, 275, function()
    local resultAngle, resultDistance, err = angleResult()
    if err then return err end
    if data.mode == "angle" then
      local editorValue = lengthEditorValue(state.profile, resultDistance)
      return displayLengthEditor(state.profile, editorValue)
    end
    return string.format("%.2f deg", resultAngle)
  end, 470, MIDSIZE or 0)

  if data.rotor == "tail" then
    children[#children + 1] = {
      type = "button", x = 575, y = 330, w = 180, h = 40, text = "Save Tail Angle",
      press = function()
        local resultAngle, _, err = angleResult()
        if err then showMessage("Invalid result", err, function() showAngle(false) end); return end
        state.saveAngle = { direction = "CW", target = "Profile", alsoProfile = true, value = resultAngle }
        showSaveAngle()
      end,
    }
  end
  page("Blade Angle", children, showMain)
end

local function commitTailAngle()
  local data = state.saveAngle
  local field = data.direction == "CW" and "tailCwAngleDeg" or "tailCcwAngleDeg"
  if data.target == "Profile" then
    state.profile[field] = data.value
    local ok, err = writeProfiles()
    if not ok then showMessage("Save failed", err, showSaveAngle); return end
    showMessage("Saved", "The " .. data.direction .. " limit was saved to this profile.", function() showAngle(false) end)
    return
  end

  local preset = catalog.findById(state.presets, state.profile.presetId)
  if not preset then showMessage("Save failed", "This profile is not linked to a preset.", showSaveAngle); return end
  preset[field] = data.value
  local ok, err = writeCatalog()
  if not ok then showMessage("Save failed", err, showSaveAngle); return end
  if data.alsoProfile then
    state.profile[field] = data.value
    ok, err = writeProfiles()
    if not ok then showMessage("Preset saved", "Preset saved, but profile failed: " .. err, function() showAngle(false) end); return end
  end
  local target = data.alsoProfile and "preset and active profile" or "preset"
  showMessage("Saved", "The " .. data.direction .. " limit was saved to the " .. target .. ".", function() showAngle(false) end)
end

showSaveAngle = function()
  local data = state.saveAngle
  local children = {}
  addLabel(children, 25, 20, "Measured angle", 250, BOLD or 0)
  addLabel(children, 285, 20, string.format("%.2f deg", data.value), 470, MIDSIZE or 0)
  addChoice(children, "Direction", 90, { "CW", "CCW" },
    function() return data.direction == "CW" and 1 or 2 end,
    function(value) data.direction = value == 1 and "CW" or "CCW" end)

  local targets = state.profile.presetId and { "Profile", "Preset" } or { "Profile" }
  addChoice(children, "Save to", 150, targets,
    function() return data.target == "Preset" and 2 or 1 end,
    function(value)
      data.target = value == 2 and "Preset" or "Profile"
      showSaveAngle()
    end)

  if data.target == "Preset" then
    addChoice(children, "Also update profile?", 210, { "Yes", "No" },
      function() return data.alsoProfile and 1 or 2 end,
      function(value) data.alsoProfile = value == 1 end)
  end

  children[#children + 1] = {
    type = "button", x = 515, y = 310, w = 115, h = 40, text = "Save",
    press = commitTailAngle,
  }
  children[#children + 1] = {
    type = "button", x = 640, y = 310, w = 115, h = 40, text = "Cancel",
    press = function() showAngle(false) end,
  }
  page("Save Tail Angle", children, function() showAngle(false) end)
end

local function profilePresetValues()
  local values = { "Manual" }
  for _, preset in ipairs(state.presets) do values[#values + 1] = presetName(preset) end
  return values
end

showProfile = function(reset)
  if reset ~= false then
    state.profileWork = cloneProfile(state.profile)
    state.presetIndex = findPresetIndex(state.profileWork.presetId)
  end
  local profile = state.profileWork
  local preset = state.presets[state.presetIndex]
  local children = {}
  local y = 5

  addChoice(children, "Preset", y, profilePresetValues(),
    function() return state.presetIndex + 1 end,
    function(value)
      state.presetIndex = value - 1
      local selectedPreset = state.presets[state.presetIndex]
      if selectedPreset then catalog.applyPreset(profile, selectedPreset) else profile.presetId = nil end
      showProfile(false)
    end)
  y = y + 58

  local gearOptions = { "Manual" }
  if preset and #preset.gearOptions > 0 then
    gearOptions = {}
    for _, option in ipairs(preset.gearOptions) do gearOptions[#gearOptions + 1] = option.label end
  end
  addChoice(children, "Gear option", y, gearOptions,
    function() return preset and profile.gearOptionIndex or 1 end,
    function(value)
      if preset and preset.gearOptions[value] then
        profile.gearOptionIndex = value
        profile.teeth = cloneArray(preset.gearOptions[value].teeth)
      end
    end)
  y = y + 58

  addChoice(children, "Units", y, { "Millimeters", "Inches" },
    function() return profile.unit == "imperial" and 2 or 1 end,
    function(value) profile.unit = value == 2 and "imperial" or "metric"; showProfile(false) end)
  y = y + 58

  addNumber(children, "Main blade length", y,
    function() return lengthEditorValue(profile, profile.mainBladeLengthMm) end,
    function(value) profile.mainBladeLengthMm = lengthFromEditor(profile, value) end,
    function(value) return displayLengthEditor(profile, value) end, 0, profile.unit == "imperial" and 8000 or 2000)
  y = y + 58
  addNumber(children, "Tail blade length", y,
    function() return lengthEditorValue(profile, profile.tailBladeLengthMm) end,
    function(value) profile.tailBladeLengthMm = lengthFromEditor(profile, value) end,
    function(value) return displayLengthEditor(profile, value) end, 0, profile.unit == "imperial" and 2000 or 500)
  y = y + 58

  addNumber(children, "Tail CW limit", y,
    function() return math.floor((profile.tailCwAngleDeg or 0) * 10 + 0.5) end,
    function(value) profile.tailCwAngleDeg = value == 0 and nil or value / 10 end,
    function(value) return value == 0 and "Not set" or string.format("%.1f deg", value / 10) end, 0, 900)
  y = y + 58
  addNumber(children, "Tail CCW limit", y,
    function() return math.floor((profile.tailCcwAngleDeg or 0) * 10 + 0.5) end,
    function(value) profile.tailCcwAngleDeg = value == 0 and nil or value / 10 end,
    function(value) return value == 0 and "Not set" or string.format("%.1f deg", value / 10) end, 0, 900)
  y = y + 58

  addLabel(children, 25, y + 8, "Gear ratio", 730, MIDSIZE or 0)
  y = y + 58

  local typeValues = {}
  for _, value in ipairs(gear.types) do typeValues[#typeValues + 1] = transmissionLabel(value) end
  addChoice(children, "Transmission", y, typeValues,
    function()
      for index, value in ipairs(gear.types) do if value == profile.gearType then return index end end
      return 1
    end,
    function(value) profile.gearType = gear.types[value]; showProfile(false) end)
  y = y + 58

  local count = gear.requiredCount(profile.gearType)
  for index = 1, count do
    local toothIndex = index
    addNumber(children, gearFieldLabel(profile.gearType, index), y,
      function() return profile.teeth[toothIndex] or 1 end,
      function(value) profile.teeth[toothIndex] = value end,
      function(value) return tostring(value) .. " teeth" end,
      1, 999)
    y = y + 58
  end

  if profile.gearType ~= "singleStage" then
    addLabel(children, 25, y + 8, "Rotorflight values", 730, MIDSIZE or 0)
    y = y + 52
    local rotorflightFields = {
      { "Motor pinion", "motorPinion" },
      { "Main gear", "mainGear" },
      { "Front pulley", "frontPulley" },
      { "Tail pulley", "tailPulley" },
    }
    for _, field in ipairs(rotorflightFields) do
      local resultKey = field[2]
      addLabel(children, 25, y + 10, field[1], 250, BOLD or 0)
      addLabel(children, 285, y + 10, function()
        local result = gear.calculate(profile.gearType, profile.teeth)
        return result and tostring(result[resultKey]) or "Not available"
      end, 470, MIDSIZE or 0)
      y = y + 52
    end
  end

  addLabel(children, 25, y + 10, "Main ratio", 250, BOLD or 0)
  addLabel(children, 285, y + 10, function()
    local result = gear.calculate(profile.gearType, profile.teeth)
    return result and string.format("%.3f : 1", result.mainRatio) or "Not available"
  end, 470, MIDSIZE or 0)
  y = y + 52
  addLabel(children, 25, y + 10, "Tail ratio", 250, BOLD or 0)
  addLabel(children, 285, y + 10, function()
    local result = gear.calculate(profile.gearType, profile.teeth)
    return result and string.format("%.3f : 1", result.tailRatio) or "Not available"
  end, 470, MIDSIZE or 0)
  y = y + 65

  children[#children + 1] = {
    type = "button", x = 485, y = y, w = 145, h = 40, text = "Save Profile",
    press = function()
      state.profile = cloneProfile(profile)
      local ok, err = writeProfiles()
      if not ok then showMessage("Save failed", err, function() showProfile(false) end); return end
      showMessage("Profile saved", "Setup values were saved for " .. state.profile.modelName .. ".", showMain)
    end,
  }
  children[#children + 1] = {
    type = "button", x = 640, y = y, w = 115, h = 40, text = "Cancel",
    press = showMain,
  }
  page("Edit Profile", children, showMain)
end

showAbout = function()
  local children = {}
  addLabel(children, 40, 35, "RC Heli Utils", 700, DBLSIZE or 0)
  addLabel(children, 40, 100, "Version " .. state.version, 700, MIDSIZE or 0)
  addLabel(children, 40, 155, "Radio: TX15 / TX16S MK1, MK2 or MK3", 700)
  addLabel(children, 40, 205, "Display: " .. LCD_W .. " x " .. LCD_H .. " touch / EdgeTX 2.11+", 700)
  addLabel(children, 40, 255, "Loaded presets: " .. #state.presets, 700)
  addLabel(children, 40, 305, "MIT License", 700)
  page("About", children, showMain)
end

local function initData()
  local warning = nil
  local version = storage.read(VERSION_PATH)
  if type(version) == "string" then state.version = string.gsub(version, "%s+", "") end

  local profileContent = storage.read(PROFILE_PATH)
  if profileContent then
    local decoded, decodeError = codec.decodeProfiles(profileContent)
    state.profiles = decoded or {}
    if decodeError then warning = decodeError end
  end

  local savedCatalog, catalogVersion = {}, nil
  local catalogContent = storage.read(PRESET_PATH)
  local catalogValid = true
  if catalogContent then
    local catalogError
    savedCatalog, catalogVersion, catalogError = codec.decodeCatalog(catalogContent)
    if catalogError then warning = catalogError; catalogValid = false end
  end
  state.presets = catalog.merge(defaultPresets, savedCatalog)
  if catalogValid and (not catalogContent or catalogVersion ~= state.version) then
    local ok, writeError = writeCatalog()
    if not ok then warning = writeError end
  end

  local key, name = currentModel()
  state.profileSaved = state.profiles[key] ~= nil
  state.profile = state.profiles[key] or emptyProfile(key, name)
  state.profile.modelName = name
  return warning
end

local function init()
  local warning = initData()
  if not supportedDisplay() then showUnsupported(); return end
  if warning then showMessage("Data warning", warning, showMain) else showMain() end
end

local function eventMatches(event, names)
  for _, name in ipairs(names) do
    local value = rawget(_G, name)
    if value ~= nil and event == value then return true end
  end
  return false
end

local function run(event)
  if state.exit then return 1 end
  if eventMatches(event, { "EVT_EXIT_BREAK", "EVT_VIRTUAL_EXIT" }) and state.back then state.back() end
  return state.exit and 1 or 0
end

return { init = init, run = run }
