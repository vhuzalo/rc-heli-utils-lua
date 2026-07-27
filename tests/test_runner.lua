local function load(path)
  return dofile("sdcard/SCRIPTS/RCHELI/" .. path)
end

local angle = load("lib/angle.lua")
local gear = load("lib/gear.lua")
local codec = load("lib/codec.lua")
local catalog = load("lib/catalog.lua")
local storage = load("lib/storage.lua")

local passed = 0
local function check(condition, message)
  if not condition then error(message or "assertion failed", 2) end
  passed = passed + 1
end

local function near(actual, expected, tolerance, message)
  check(math.abs(actual - expected) <= tolerance,
    message or string.format("expected %.6f, got %.6f", expected, actual))
end

local distance = assert(angle.distanceFromAngle(360, 12, "main"))
near(distance, 149.696, 0.01)
near(assert(angle.angleFromDistance(360, distance, "main")), 12, 0.001)
check(angle.distanceFromAngle(360, 26, "main") == nil, "main angle limit was not enforced")
check(angle.distanceFromAngle(100, 45, "tail") ~= nil, "valid tail angle was rejected")
near(assert(angle.angleFromDistance(100, 200, "tail")), 90, 0.001)
check(angle.angleFromDistance(100, 201, "tail") == nil, "impossible geometry was accepted")
near(angle.inchesToMm(1), 25.4, 0.0001)
near(angle.mmToInches(25.4), 1, 0.0001)

local cases = {
  { "singleStage", { 12, 121, 36, 18 }, 10.0833, 2.0 },
  { "twoStageType1", { 21, 56, 18, 68, 34, 26 }, 10.074, 4.940 },
  { "twoStageType2", { 21, 54, 17, 66, 57, 14 }, 9.983, 4.071 },
  { "twoStageType3", { 13, 42, 19, 61, 14, 9, 9 }, 10.372, 4.357 },
}
for _, case in ipairs(cases) do
  local result = assert(gear.calculate(case[1], case[2]))
  near(result.mainRatio, case[3], 0.001)
  near(result.tailRatio, case[4], 0.001)
end
local type1Rotorflight = assert(gear.calculate("twoStageType1", { 21, 56, 18, 68, 34, 26 }))
check(type1Rotorflight.motorPinion == 378, "two-stage motor pinion value is incorrect")
check(type1Rotorflight.mainGear == 3808, "two-stage main gear value is incorrect")
check(type1Rotorflight.frontPulley == 2312, "two-stage front pulley value is incorrect")
check(type1Rotorflight.tailPulley == 468, "two-stage tail pulley value is incorrect")
check(gear.calculate("singleStage", { 0, 100, 10, 10 }) == nil, "invalid teeth were accepted")

local profiles = {
  ["models/heli.yml"] = {
    modelKey = "models/heli.yml", modelName = "Heli|One", presetId = "preset-1", unit = "imperial",
    mainBladeLengthMm = 700, tailBladeLengthMm = 105, tailCwAngleDeg = 31.2,
    tailCcwAngleDeg = 28.4, gearType = "singleStage", gearOptionIndex = 2,
    teeth = { 11, 106, 100, 21 },
  },
}
local encodedProfiles = codec.encodeProfiles(profiles)
local decodedProfiles, profileError = codec.decodeProfiles(encodedProfiles)
check(profileError == nil, profileError)
local decoded = decodedProfiles["models/heli.yml"]
check(decoded.modelName == "Heli|One", "escaped profile name was not restored")
near(decoded.tailCwAngleDeg, 31.2, 0.001)
check(decoded.teeth[1] == 11 and decoded.teeth[4] == 21, "teeth were not restored")
local twoStageProfiles = {
  ["models/raw700.yml"] = {
    modelKey = "models/raw700.yml", modelName = "SAB RAW 700", presetId = "sab-raw-700", unit = "metric",
    mainBladeLengthMm = 700, tailBladeLengthMm = 105,
    tailCwAngleDeg = nil, tailCcwAngleDeg = nil,
    gearType = "twoStageType1", gearOptionIndex = 1,
    teeth = { 21, 56, 18, 69, 34, 26 },
  },
}
local decodedTwoStage = assert(codec.decodeProfiles(codec.encodeProfiles(twoStageProfiles)))["models/raw700.yml"]
for index, expected in ipairs(twoStageProfiles["models/raw700.yml"].teeth) do
  check(decodedTwoStage.teeth[index] == expected, "two-stage Z" .. index .. " was not restored")
end
local _, invalidProfileError = codec.decodeProfiles("bad data")
check(invalidProfileError ~= nil, "invalid profile data was accepted")

local defaults = {
  { id = "a", brand = "Brand", model = "A", variant = "", gearTrainType = "singleStage", gearOptions = {}, mainBladeRangeMm = {}, tailBladeRangeMm = {} },
  { id = "b", brand = "Brand", model = "B", variant = "", gearTrainType = "singleStage", gearOptions = {}, mainBladeRangeMm = {}, tailBladeRangeMm = {} },
}
local merged = catalog.merge(defaults, {
  a = { id = "a", brand = "Old", model = "Old", variant = "", tailCwAngleDeg = 30 },
  retired = { id = "retired", brand = "Old", model = "Retired", variant = "", tailCcwAngleDeg = 29 },
})
check(#merged == 3, "catalog migration lost entries")
local presetA = catalog.findById(merged, "a")
check(presetA.brand == "Brand", "default metadata was not refreshed")
near(presetA.tailCwAngleDeg, 30, 0.001)
local retired = catalog.findById(merged, "retired")
check(retired.retired == true, "unknown catalog entry was not retained")

local encodedCatalog = codec.encodeCatalog(catalog.toRecords(merged), "1.2.3")
local decodedCatalog, catalogVersion, catalogError = codec.decodeCatalog(encodedCatalog)
check(catalogError == nil and catalogVersion == "1.2.3", "catalog header did not round-trip")
near(decodedCatalog.a.tailCwAngleDeg, 30, 0.001)

-- EdgeTX does not guarantee Lua's optional string method metatable. Production
-- code must use string.gsub(value, ...) rather than value:gsub(...).
local stringMetatable = debug.getmetatable("")
debug.setmetatable("", nil)
local noMetatableEncoding = codec.encodeProfiles(profiles)
debug.setmetatable("", stringMetatable)
check(type(noMetatableEncoding) == "string", "codec depends on the string method metatable")

-- Memory-constrained EdgeTX builds may omit the optional table library.
local temporaryPath = os.tmpname()
local tableLibrary = table
table = nil
local noTableEncoding = codec.encodeProfiles(profiles)
local noTableMerge = catalog.merge({
  { id = "z", brand = "Z", model = "Z", variant = "", gearOptions = {} },
  { id = "a", brand = "A", model = "A", variant = "", gearOptions = {} },
}, {})
local writeOk = storage.write(temporaryPath, "storage-test")
local storedContent = storage.read(temporaryPath)
table = tableLibrary
os.remove(temporaryPath)
check(type(noTableEncoding) == "string", "codec depends on the optional table library")
check(noTableMerge[1].id == "a", "catalog sorting depends on the optional table library")
check(writeOk and storedContent == "storage-test", "storage depends on the optional table library")

print(string.format("Lua domain tests passed: %d assertions", passed))
