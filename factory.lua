-- factory step 1: spare blaze rods from the EMC farms -> RM furnaces -> black hole unit
--   factory            run          factory setup       choose the furnace condenser again
--   factory goal 5000  stop making furnaces at this many      factory speed 5   stacks moved per second
local FILE = ".factory"
local ROD = "minecraft:blaze_rod"
local RESERVE = 10 * 64     -- rods always left in every farm
local OUT = 43              -- MK2: slots 1-42 are input, 43-84 output
local args = { ... }

local cfg = { goal = 1000, speed = 5 }
if fs.exists(FILE) then
  local f = fs.open(FILE, "r")
  local ok, t = pcall(textutils.unserialize, f.readAll())
  f.close()
  if ok and type(t) == "table" then for k, v in pairs(t) do cfg[k] = v end end
end
local function save()
  local f = fs.open(FILE, "w")
  f.write(textutils.serialize(cfg))
  f.close()
end
if args[1] == "goal" or args[1] == "speed" then
  local n = tonumber(args[2])
  if not n or n < 1 then error("Use: factory " .. args[1] .. " <number>", 0) end
  cfg[args[1]] = math.floor(args[1] == "speed" and math.min(n, 20) or n)
  save()
  print(args[1] .. " is now " .. cfg[args[1]])
  return
end

local function call(n, m, ...) return peripheral.call(n, m, ...) end
local function find(what)
  local l = {}
  for _, n in ipairs(peripheral.getNames()) do if n:find(what) then l[#l + 1] = n end end
  table.sort(l, function(a, b) return (tonumber(a:match("%d+$")) or 0) < (tonumber(b:match("%d+$")) or 0) end)
  return l
end
local function together(list, fn)
  for i = 1, #list, 16 do
    local jobs = {}
    for j = i, math.min(i + 15, #list) do jobs[#jobs + 1] = function() pcall(fn, list[j]) end end
    parallel.waitForAll(unpack(jobs))
  end
end
local function output(n)
  local l, item, count = call(n, "list"), nil, 0
  for s, i in pairs(l) do if s >= OUT then item, count = i, count + i.count end end
  return item, count, l
end
local function commas(n)
  return (tostring(math.floor(n)):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse())
end

-- ---------- choose the furnace condenser once ----------
if args[1] == "setup" or not cfg.maker or not peripheral.isPresent(cfg.maker) then
  local cs, info = find("condenser_mk2_%d+$"), {}
  if #cs == 0 then error("No MK2 condensers on the network. Is the modem red?", 0) end
  together(cs, function(n)
    local i, c = output(n)
    info[n] = i and (c .. " " .. i.name:match("([^:]+)$")) or "nothing yet"
  end)
  local other = 0
  term.clear() term.setCursorPos(1, 1)
  print("Condensers that don't make blaze rods:")
  for _, n in ipairs(cs) do
    if info[n] and not info[n]:find("blaze_rod") then other = other + 1 print("  " .. n:match("%d+$") .. ": " .. info[n]) end
  end
  print((#cs - other) .. " others make blaze rods.")
  while true do
    write("Number of the RM furnace condenser: ")
    local a, hit = read():match("%d+"), nil
    for _, n in ipairs(cs) do if a and n:match("%d+$") == a then hit = n end end
    if not hit then print("There is no condenser with that number.")
    elseif (info[hit] or ""):find("blaze_rod") then print("That one makes blaze rods.")
    else cfg.maker = hit save() break end
  end
end

-- ---------- work ----------
local farms, turn, moved, state = {}, 0, 0, "Starting..."
local made, low = 0, {}     -- furnaces stored since start, farms down to their reserve
local unit, stock, product = nil, 0, cfg.product
local lookAgain, recount, looked = 0, 0, -99

local function findFarms()
  farms = {}
  together(find("condenser_mk2_%d+$"), function(n)
    if n == cfg.maker then return end
    local i = output(n)
    if i and i.name == ROD then farms[#farms + 1] = n end
  end)
  table.sort(farms)
  lookAgain = os.clock() + 300
end
local function same(i) return i and product and i.name == product.name and (i.damage or 0) == product.damage end
local function findUnit()
  if os.clock() - looked < 30 then return end
  looked = os.clock()
  local empty
  unit = nil
  together(find("black_hole_unit"), function(n)
    local _, i = next(call(n, "list"))
    if same(i) then unit, stock = n, i.count elseif not i then empty = empty or n end
  end)
  if not unit then unit, stock = empty, 0 end
end

local function step()
  if os.clock() >= lookAgain then findFarms() end
  -- finished furnaces -> unit
  local item, count, l = output(cfg.maker)
  if item and item.name == ROD then error("Condenser " .. cfg.maker:match("%d+$") .. " makes blaze rods. Run: factory setup", 0) end
  if item and not same(item) then
    product = { name = item.name, damage = item.damage or 0 }
    cfg.product, unit, looked = product, nil, -99
    save()
  end
  if product and not unit then findUnit() end
  if unit and os.clock() >= recount then
    local _, i = next(call(unit, "list"))
    if i and not same(i) then unit, looked = nil, -99 else stock, recount = i and i.count or 0, os.clock() + 30 end
  end
  if item and unit then
    local tries = 0
    for s, i in pairs(l) do
      if s >= OUT and tries < 4 then
        tries = tries + 1
        local n = call(cfg.maker, "pushItems", unit, s) or 0
        stock, count, made = stock + n, count - n, made + n
        if n == 0 then unit = nil break end
      end
    end
  end
  if item and not unit then state = "No free black hole unit for the furnaces" return end
  if stock + count >= cfg.goal then state = "Goal reached, resting" return end
  -- spare rods -> furnace condenser, one farm per second
  local waiting = 0
  for s, i in pairs(l) do if s < OUT then waiting = waiting + i.count end end
  if waiting > 30 * 64 then state = "Furnace condenser is busy" return end
  if #farms == 0 then state = "No blaze rod farms found" lookAgain = math.min(lookAgain, os.clock() + 30) return end
  turn = turn % #farms + 1
  local _, have, fl = output(farms[turn])
  local left = cfg.speed
  low[farms[turn]] = have - 64 < RESERVE or nil
  for s, i in pairs(fl) do
    if left == 0 or have - i.count < RESERVE then break end
    if s >= OUT and i.name == ROD then
      local n = call(farms[turn], "pushItems", cfg.maker, s) or 0
      moved, have, left = moved + n, have - n, left - 1
      if n == 0 then break end
    end
  end
  state = "Making furnaces"
end

local ROD_EMC = 1536
local WINDOW = 300          -- rates are measured over the last 5 minutes
local began, log = os.clock(), {}
local function short(n)
  for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "k" } }) do
    if n >= u[1] then return ("%.1f%s"):format(n / u[1], u[2]) end
  end
  return ("%d"):format(n)
end
local function time(sec)
  local m = math.floor(sec / 60)
  if m >= 1440 then return ("%dd %dh"):format(math.floor(m / 1440), math.floor(m % 1440 / 60)) end
  if m >= 60 then return ("%dh %dm"):format(math.floor(m / 60), m % 60) end
  return m .. "m"
end
local function line(y, a, b, colour)
  term.setCursorPos(1, y)
  term.setTextColour(colours.lightGrey)
  term.write(a)
  term.setCursorPos(16, y)
  term.setTextColour(colour or colours.white)
  term.write(b)
end
local function show()
  local now = os.clock()
  log[#log + 1] = { now, moved, made }
  while now - log[1][1] > WINDOW do table.remove(log, 1) end
  local span = now - log[1][1]
  local rods = span > 0 and (moved - log[1][2]) / span or 0
  local per = span >= 60 and (made - log[1][3]) / span * 60 or nil
  local lows = 0
  for _ in pairs(low) do lows = lows + 1 end
  term.setBackgroundColour(colours.black)
  term.clear()
  term.setCursorPos(1, 1)
  term.setTextColour(colours.yellow)
  term.write("FACTORY: blaze rods > RM furnaces")
  line(3, "In storage", commas(stock) .. " of " .. commas(cfg.goal), colours.lime)
  local p = math.min(1, stock / cfg.goal)
  term.setCursorPos(1, 4)
  term.setBackgroundColour(colours.green) term.write((" "):rep(math.floor(p * 40)))
  term.setBackgroundColour(colours.grey) term.write((" "):rep(40 - math.floor(p * 40)))
  term.setBackgroundColour(colours.black)
  term.setTextColour(colours.white) term.write((" %.1f%%"):format(p * 100))
  line(6, "Per minute", per and ("%.1f furnaces"):format(per) or "measuring...")
  line(7, "Per hour", per and commas(per * 60) .. " furnaces" or "-")
  line(8, "Per day", per and commas(per * 1440) .. " furnaces" or "-")
  line(9, "Goal in", stock >= cfg.goal and "reached" or per and per > 0 and time((cfg.goal - stock) / per * 60) or "-")
  line(11, "Rods", commas(rods) .. " per second")
  line(12, "EMC", short(rods * ROD_EMC) .. " per second")
  line(13, "Farms", #farms .. (lows > 0 and " (" .. lows .. " running low)" or ""), lows > 0 and colours.orange)
  line(14, "Made", commas(made) .. " in " .. time(now - began) .. " since start")
  line(15, "Stored in", unit and "unit " .. (unit:match("%d+$") or unit) or "-")
  term.setCursorPos(1, 17)
  term.setTextColour(state == "Making furnaces" and colours.lime or colours.orange)
  print(state)
  term.setTextColour(colours.grey)
  term.write("Hold Ctrl+T to stop")
  term.setTextColour(colours.white)
end
while true do
  local ok, err = pcall(step)
  if not ok then
    if tostring(err):find("Terminated") then print("Stopped.") return end
    state = tostring(err)
  end
  show()
  sleep(ok and 1 or 5)
end
