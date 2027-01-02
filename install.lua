-- STORAGE installer / updater
--   wget run https://raw.githubusercontent.com/TheWhiteRabbit78/cc-tekkit2-storage/main/install.lua
-- Same command on the base computer and on the pocket computer.
--   Factory computer: same command with  factory  at the end, update with factory-update
-- Run storage-update again any time to get the latest version.

local REPO = "TheWhiteRabbit78/cc-tekkit2-storage"
local DEST = "/cc-storage/"
local factory = (...) == "factory"
local NAME = factory and "factory" or "storage"
local MAIN = factory and "factory.lua" or pocket and "pocket.lua" or "storage.lua"
local FILES = (factory or pocket) and { MAIN } or { "storage.lua", "icons.lua" }

if not http then error("HTTP is disabled on this server", 0) end

-- GitHub caches ".../main/..." for a few minutes, so use the newest commit id instead
local ref = "main"
local api = http.get("https://api.github.com/repos/" .. REPO .. "/commits/main", { ["Accept"] = "application/vnd.github.sha" })
if api then
  local sha = api.readAll():match("^%x+")
  api.close()
  if sha and #sha >= 7 then ref = sha end
end
print("Storage, version " .. ref:sub(1, 7))

local function get(name)
  local r = http.get("https://raw.githubusercontent.com/" .. REPO .. "/" .. ref .. "/" .. name)
  if not r then error("Could not download " .. name .. ". Nothing was changed.", 0) end
  local s = r.readAll()
  r.close()
  if not loadstring(s) then error(name .. " arrived broken. Nothing was changed.", 0) end
  return s
end
local function write(path, s)
  local f = fs.open(path, "w")
  if not f then error("Could not write " .. path .. " (disk full?)", 0) end
  f.write(s)
  f.close()
end

-- download everything first, then write
local got = {}
for _, n in ipairs(FILES) do got[n] = get(n) print("  " .. n) end
local installer = get("install.lua")
if not fs.exists(DEST) then fs.makeDir(DEST) end
for n, s in pairs(got) do write(DEST .. n, s) end
write("/" .. NAME, 'shell.run("' .. DEST .. MAIN .. '", ...)\n')
if factory then
  write(DEST .. "install.lua", installer)
  write("/factory-update", 'shell.run("' .. DEST .. 'install.lua", "factory")\n')
else write("/storage-update", installer) end
print("Done. Run: " .. NAME)
