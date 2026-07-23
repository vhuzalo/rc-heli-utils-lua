-- toolName = TNS|RC Heli Utils|TNE

local appChunk = loadScript("/SCRIPTS/RCHELI/app.lua")

if not appChunk then
  local function init()
    lvgl.clear()
    lvgl.build({ {
      type = "page",
      title = "RC Heli Utils",
      subtitle = "Installation error",
      children = {
        { type = "label", x = 50, y = 80, w = 700, text = "Missing /SCRIPTS/RCHELI/app.lua" },
      },
    } })
  end

  return { init = init, run = function() return 0 end, useLvgl = true }
end

local app = appChunk()
return { init = app.init, run = app.run, useLvgl = true }
