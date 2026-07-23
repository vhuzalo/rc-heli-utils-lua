local M = {}

M.types = { "singleStage", "twoStageType1", "twoStageType2", "twoStageType3" }

local required = {
  singleStage = 4,
  twoStageType1 = 6,
  twoStageType2 = 6,
  twoStageType3 = 7,
}

function M.requiredCount(gearType)
  return required[gearType] or 0
end

function M.calculate(gearType, teeth)
  local count = required[gearType]
  if not count then
    return nil, "Unknown transmission type"
  end

  for index = 1, count do
    local value = teeth[index]
    if type(value) ~= "number" or value <= 0 or value % 1 ~= 0 then
      return nil, "Z" .. index .. " must be a positive integer"
    end
  end

  local motorPinion, mainGear, tailPulley, frontPulley
  if gearType == "singleStage" then
    motorPinion = teeth[1]
    mainGear = teeth[2]
    frontPulley = teeth[3]
    tailPulley = teeth[4]
  elseif gearType == "twoStageType1" then
    motorPinion = teeth[1] * teeth[3]
    mainGear = teeth[2] * teeth[4]
    tailPulley = teeth[3] * teeth[6]
    frontPulley = teeth[4] * teeth[5]
  elseif gearType == "twoStageType2" then
    motorPinion = teeth[1] * teeth[3]
    mainGear = teeth[2] * teeth[4]
    tailPulley = teeth[6]
    frontPulley = teeth[5]
  else
    motorPinion = teeth[1] * teeth[3]
    mainGear = teeth[2] * teeth[4]
    tailPulley = teeth[5] * teeth[7]
    frontPulley = teeth[4] * teeth[6]
  end

  return {
    motorPinion = motorPinion,
    mainGear = mainGear,
    tailPulley = tailPulley,
    frontPulley = frontPulley,
    mainRatio = mainGear / motorPinion,
    tailRatio = frontPulley / tailPulley,
  }
end

return M
