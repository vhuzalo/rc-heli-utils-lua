local M = {}

local function join(values, separator)
  local result = ""
  for index = 1, #values do
    if index > 1 then result = result .. separator end
    result = result .. values[index]
  end
  return result
end

local function sortStrings(values)
  for index = 2, #values do
    local value = values[index]
    local position = index - 1
    while position >= 1 and values[position] > value do
      values[position + 1] = values[position]
      position = position - 1
    end
    values[position + 1] = value
  end
end

local function encode(value)
  if value == nil then return "" end
  local encoded = string.gsub(tostring(value), "%%", "%%25")
  encoded = string.gsub(encoded, "|", "%%7C")
  encoded = string.gsub(encoded, "\r", "%%0D")
  return string.gsub(encoded, "\n", "%%0A")
end

local function decode(value)
  return string.gsub(value or "", "%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
end

local function split(line)
  local fields = {}
  local start = 1
  while true do
    local separator = string.find(line, "|", start, true)
    if not separator then
      fields[#fields + 1] = string.sub(line, start)
      break
    end
    fields[#fields + 1] = string.sub(line, start, separator - 1)
    start = separator + 1
  end
  return fields
end

local function numberOrNil(value)
  if value == nil or value == "" then return nil end
  return tonumber(value)
end

function M.encodeProfiles(profiles)
  local lines = { "RCHELI_PROFILES|2" }
  local keys = {}
  for key in pairs(profiles) do keys[#keys + 1] = key end
  sortStrings(keys)

  for _, key in ipairs(keys) do
    local profile = profiles[key]
    local fields = {}
    fields[1], fields[2], fields[3] = "P", key, profile.modelName
    fields[4], fields[5] = profile.presetId, profile.unit
    fields[6], fields[7] = profile.mainBladeLengthMm, profile.tailBladeLengthMm
    fields[8], fields[9] = profile.tailCwAngleDeg, profile.tailCcwAngleDeg
    fields[10], fields[11] = profile.gearType, profile.gearOptionIndex
    for index = 1, 7 do fields[11 + index] = profile.teeth[index] end
    for index = 1, 18 do fields[index] = encode(fields[index]) end
    lines[#lines + 1] = join(fields, "|")
  end
  return join(lines, "\n") .. "\n"
end

function M.decodeProfiles(content)
  local profiles = {}
  local headerSeen = false
  for line in string.gmatch(content or "", "[^\r\n]+") do
    local fields = split(line)
    if fields[1] == "RCHELI_PROFILES" then
      headerSeen = tonumber(fields[2]) ~= nil
    elseif fields[1] == "P" and headerSeen then
      for index = 2, #fields do fields[index] = decode(fields[index]) end
      local key = fields[2]
      local teeth = {}
      for index = 1, 7 do teeth[index] = numberOrNil(fields[11 + index]) end
      profiles[key] = {
        modelKey = key,
        modelName = fields[3],
        presetId = fields[4] ~= "" and fields[4] or nil,
        unit = fields[5] ~= "" and fields[5] or "metric",
        mainBladeLengthMm = numberOrNil(fields[6]),
        tailBladeLengthMm = numberOrNil(fields[7]),
        tailCwAngleDeg = numberOrNil(fields[8]),
        tailCcwAngleDeg = numberOrNil(fields[9]),
        gearType = fields[10] ~= "" and fields[10] or "singleStage",
        gearOptionIndex = numberOrNil(fields[11]) or 1,
        teeth = teeth,
      }
    end
  end
  if not headerSeen then return profiles, "Invalid profiles file" end
  return profiles, nil
end

function M.encodeCatalog(entries, version)
  local lines = { "RCHELI_PRESETS|2|" .. encode(version or "") }
  for _, entry in ipairs(entries) do
    local fields = {}
    fields[1], fields[2], fields[3] = "R", entry.id, entry.brand
    fields[4], fields[5] = entry.model, entry.variant
    fields[6], fields[7] = entry.tailCwAngleDeg, entry.tailCcwAngleDeg
    for index = 1, 7 do fields[index] = encode(fields[index]) end
    lines[#lines + 1] = join(fields, "|")
  end
  return join(lines, "\n") .. "\n"
end

function M.decodeCatalog(content)
  local entries, version = {}, nil
  local headerSeen = false
  for line in string.gmatch(content or "", "[^\r\n]+") do
    local fields = split(line)
    if fields[1] == "RCHELI_PRESETS" then
      headerSeen = tonumber(fields[2]) ~= nil
      version = decode(fields[3])
    elseif fields[1] == "R" and headerSeen then
      for index = 2, #fields do fields[index] = decode(fields[index]) end
      entries[fields[2]] = {
        id = fields[2], brand = fields[3], model = fields[4], variant = fields[5],
        tailCwAngleDeg = numberOrNil(fields[6]),
        tailCcwAngleDeg = numberOrNil(fields[7]),
      }
    end
  end
  if not headerSeen then return entries, version, "Invalid preset catalog" end
  return entries, version, nil
end

-- Memory-constrained radios only need records whose editable tail limits differ
-- from the bundled defaults. Avoid retaining one table for every preset.
function M.decodeCatalogOverrides(content)
  local entries, version = {}, nil
  local headerSeen = false
  for line in string.gmatch(content or "", "[^\r\n]+") do
    local fields = split(line)
    if fields[1] == "RCHELI_PRESETS" then
      headerSeen = tonumber(fields[2]) ~= nil
      version = decode(fields[3])
    elseif fields[1] == "R" and headerSeen then
      for index = 2, #fields do fields[index] = decode(fields[index]) end
      local cw, ccw = numberOrNil(fields[6]), numberOrNil(fields[7])
      if cw ~= nil or ccw ~= nil then
        entries[fields[2]] = {
          id = fields[2], brand = fields[3], model = fields[4], variant = fields[5],
          tailCwAngleDeg = cw, tailCcwAngleDeg = ccw,
        }
      end
    end
  end
  if not headerSeen then return entries, version, "Invalid preset catalog" end
  return entries, version, nil
end

return M
