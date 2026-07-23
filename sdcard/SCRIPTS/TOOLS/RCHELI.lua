-- toolName = TNS|RC Heli Utils|TNE

-- EdgeTX invokes files in SCRIPTS/TOOLS only to resolve the one-time script.
-- The returned script then receives the actual key/encoder events.
local function run()
  return "/SCRIPTS/RCHELI/tool.lua"
end

return { run = run }
