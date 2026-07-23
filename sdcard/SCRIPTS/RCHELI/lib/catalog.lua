local M = {}

local function copyArray(values)
  local copy = {}
  for index, value in ipairs(values or {}) do copy[index] = value end
  return copy
end

local function midpoint(range)
  if not range or #range == 0 then return nil end
  if #range == 1 then return range[1] end
  return (range[1] + range[#range]) / 2
end

function M.merge(defaults, savedById)
  local merged, seen = {}, {}
  for _, preset in ipairs(defaults) do
    local saved = savedById and savedById[preset.id]
    preset.tailCwAngleDeg = saved and saved.tailCwAngleDeg or nil
    preset.tailCcwAngleDeg = saved and saved.tailCcwAngleDeg or nil
    merged[#merged + 1] = preset
    seen[preset.id] = true
  end

  if savedById then
    for id, saved in pairs(savedById) do
      if not seen[id] then
        merged[#merged + 1] = {
          id = id,
          brand = saved.brand,
          model = saved.model,
          variant = saved.variant,
          classSize = 0,
          gearTrainType = "singleStage",
          mainBladeRangeMm = {},
          tailBladeRangeMm = {},
          gearOptions = {},
          tailCwAngleDeg = saved.tailCwAngleDeg,
          tailCcwAngleDeg = saved.tailCcwAngleDeg,
          retired = true,
        }
      end
    end
  end

  for index = 2, #merged do
    local value = merged[index]
    local valueName = (value.brand or "") .. " " .. (value.model or "") .. " " .. (value.variant or "")
    local position = index - 1
    while position >= 1 do
      local previous = merged[position]
      local previousName = (previous.brand or "") .. " " .. (previous.model or "") .. " " .. (previous.variant or "")
      if previousName <= valueName then break end
      merged[position + 1] = previous
      position = position - 1
    end
    merged[position + 1] = value
  end
  return merged
end

function M.toRecords(presets)
  local records = {}
  for _, preset in ipairs(presets) do
    records[#records + 1] = {
      id = preset.id,
      brand = preset.brand,
      model = preset.model,
      variant = preset.variant,
      tailCwAngleDeg = preset.tailCwAngleDeg,
      tailCcwAngleDeg = preset.tailCcwAngleDeg,
    }
  end
  return records
end

function M.findById(presets, id)
  if not id then return nil, nil end
  for index, preset in ipairs(presets) do
    if preset.id == id then return preset, index end
  end
  return nil, nil
end

function M.defaultGearOption(preset)
  if not preset or not preset.gearOptions then return nil, nil end
  for index, option in ipairs(preset.gearOptions) do
    if option.isDefault then return option, index end
  end
  return preset.gearOptions[1], preset.gearOptions[1] and 1 or nil
end

function M.applyPreset(profile, preset, optionIndex)
  local option = preset and preset.gearOptions and preset.gearOptions[optionIndex or 1]
  if not option then option, optionIndex = M.defaultGearOption(preset) end
  profile.presetId = preset and preset.id or nil
  profile.gearOptionIndex = optionIndex or 1
  profile.mainBladeLengthMm = midpoint(preset and preset.mainBladeRangeMm)
  profile.tailBladeLengthMm = midpoint(preset and preset.tailBladeRangeMm)
  profile.tailCwAngleDeg = preset and preset.tailCwAngleDeg or nil
  profile.tailCcwAngleDeg = preset and preset.tailCcwAngleDeg or nil
  profile.gearType = preset and preset.gearTrainType or "singleStage"
  profile.teeth = copyArray(option and option.teeth or {})
  return profile
end

return M
