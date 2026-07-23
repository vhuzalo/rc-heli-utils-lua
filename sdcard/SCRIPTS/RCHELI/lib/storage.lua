local M = {}

local function readChunk(file, size)
  local ok, data = pcall(io.read, file, size)
  if ok then return data end
  return file:read(size)
end

local function writeChunk(file, data)
  local ok, result = pcall(io.write, file, data)
  if ok then return result ~= nil end
  local written = file:write(data)
  return written ~= nil
end

function M.read(path)
  local file = io.open(path, "r")
  if not file then return nil, "Cannot open " .. path end
  local chunks = {}
  while true do
    local data = readChunk(file, 512)
    if not data or #data == 0 then break end
    chunks[#chunks + 1] = data
  end
  io.close(file)
  local content = ""
  for index = 1, #chunks do content = content .. chunks[index] end
  return content
end

function M.write(path, content)
  local file = io.open(path, "w")
  if not file then return nil, "Cannot open " .. path .. " for writing" end
  local ok = writeChunk(file, content)
  io.close(file)
  if not ok then return nil, "Cannot write " .. path end
  return true
end

return M
