local M = {}

local function finite(value)
  return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function M.distanceFromAngle(bladeLength, angle, rotor)
  if not finite(bladeLength) or bladeLength <= 0 then
    return nil, "Blade length must be greater than zero"
  end
  if not finite(angle) then
    return nil, "Angle is required"
  end
  if rotor ~= "tail" and math.abs(angle) > 25 then
    return nil, "Main rotor angle must be 25 degrees or less"
  end

  return 2 * bladeLength * math.sin(math.abs(angle) * math.pi / 180)
end

function M.angleFromDistance(bladeLength, distance, rotor)
  if not finite(bladeLength) or bladeLength <= 0 then
    return nil, "Blade length must be greater than zero"
  end
  if not finite(distance) or distance < 0 or distance > bladeLength * 2 then
    return nil, "Distance is outside the geometric range"
  end

  local angle = math.asin(distance / (2 * bladeLength)) * 180 / math.pi
  if rotor ~= "tail" and angle > 25 then
    return nil, "Main rotor angle must be 25 degrees or less"
  end
  return angle
end

function M.mmToInches(value)
  return value / 25.4
end

function M.inchesToMm(value)
  return value * 25.4
end

return M
