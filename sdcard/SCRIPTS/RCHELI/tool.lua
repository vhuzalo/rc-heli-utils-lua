local monochrome = LCD_W == 212 and LCD_H == 64
local appPath = monochrome and "/SCRIPTS/RCHELI/bw_app.lua" or "/SCRIPTS/RCHELI/app.lua"
local appChunk = loadScript(appPath)

if not appChunk then
  if monochrome then
    return {
      init = function() end,
      run = function()
        lcd.clear()
        lcd.drawText(0, 0, "RC Heli Utils", BOLD or 0)
        lcd.drawText(0, 10, "Missing bw_app.lua", 0)
        return 0
      end,
    }
  end
  local function init()
    lvgl.clear()
    lvgl.build({ {
      type = "page", title = "RC Heli Utils", subtitle = "Installation error",
      children = { { type = "label", x = 50, y = 80, w = 700, text = "Missing app.lua" } },
    } })
  end
  return { init = init, run = function() return 0 end, useLvgl = true }
end

local app = appChunk()
return { init = app.init, run = app.run, useLvgl = not monochrome }
