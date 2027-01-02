-- factory step 1: spare blaze rods from the EMC farms -> RM furnaces -> black hole unit
--   factory            run          factory setup       choose the furnace condensers again
--   factory goal 5000  stop making furnaces at this many      factory speed 5   stacks per second into each condenser (max 20)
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
if cfg.maker then cfg.makers, cfg.maker = cfg.makers or { cfg.maker }, nil end   -- older versions knew only one
cfg.makers = cfg.makers or {}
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
local function num(n) return n:match("%d+$") or n end
local function together(list, fn, size)
  size = size or 8
  for i = 1, #list, size do
    local jobs = {}
    for j = i, math.min(i + size - 1, #list) do jobs[#jobs + 1] = function() pcall(fn, list[j]) end end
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

-- ---------- choose the furnace condensers once ----------
local there = false
for _, n in ipairs(cfg.makers) do there = there or peripheral.isPresent(n) end
if args[1] == "setup" or not there then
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
    if info[n] and not info[n]:find("blaze_rod") then other = other + 1 print("  " .. num(n) .. ": " .. info[n]) end
  end
  print((#cs - other) .. " others make blaze rods.")
  print("You can give several, like: 248 249 250")
  while true do
    write("RM furnace condensers: ")
    local picked, got, bad = {}, {}, nil
    for a in read():gmatch("%d+") do
      local hit
      for _, n in ipairs(cs) do if num(n) == a then hit = n end end
      if not hit then bad = bad or "There is no condenser with number " .. a .. "."
      elseif (info[hit] or ""):find("blaze_rod") then bad = bad or a .. " makes blaze rods."
      elseif not got[hit] then got[hit] = true picked[#picked + 1] = hit end
    end
    if bad then print(bad) elseif #picked > 0 then cfg.makers, cfg.product = picked, nil save() break end
  end
end

-- ---------- work ----------
local farms, turn, moved, state = {}, 0, 0, "Starting..."
local makers = cfg.makers
local isMaker, took = {}, {}   -- took: rods each furnace condenser got
for _, n in ipairs(makers) do isMaker[n], took[n] = true, 0 end
local lastMove, crowded, found, active = os.clock() - 1, false, 1, #makers   -- found: share of wanted stacks the farms had
local made = 0              -- furnaces stored since start
local seen = {}             -- per farm: rods it had, how many we left, when, and what it makes per second
local FULL = 42 * 64
local page = "main"
local unit, stock, product = nil, 0, cfg.product
local lookAgain, recount, looked = 0, 0, -99

local function findFarms()
  farms = {}
  together(find("condenser_mk2_%d+$"), function(n)
    if isMaker[n] then return end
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
  -- look into all furnace condensers
  local inside, good, problem, count = {}, {}, nil, 0
  together(makers, function(n)
    local item, c, l = output(n)
    inside[n] = { item = item, count = c, list = l }
  end)
  for _, n in ipairs(makers) do
    local i = inside[n]
    if not i then problem = problem or "Condenser " .. num(n) .. " is missing, check its modem"
    elseif i.item and i.item.name == ROD then problem = problem or "Condenser " .. num(n) .. " makes blaze rods, set it to furnaces"
    else
      if i.item and not same(i.item) and (not product or #makers == 1) then
        product = { name = i.item.name, damage = i.item.damage or 0 }
        cfg.product, unit, looked = product, nil, -99
        save()
      end
      if i.item and not same(i.item) then
        problem = problem or "Condenser " .. num(n) .. " makes " .. i.item.name:match("([^:]+)$")
      else
        good[#good + 1], count = n, count + i.count
      end
    end
  end
  if #good == 0 then state = problem return end
  active = #good
  -- finished furnaces -> unit
  if product and not unit then findUnit() end
  if unit and os.clock() >= recount then
    local _, i = next(call(unit, "list"))
    if i and not same(i) then unit, looked = nil, -99 else stock, recount = i and i.count or 0, os.clock() + 30 end
  end
  if count > 0 and unit then
    local out, to = {}, unit
    for _, n in ipairs(good) do
      local tries = 0
      for s in pairs(inside[n].list) do
        if s >= OUT and tries < 4 then tries = tries + 1 out[#out + 1] = { n, s } end
      end
    end
    together(out, function(q)
      local n = call(q[1], "pushItems", to, q[2]) or 0
      stock, count, made = stock + n, count - n, made + n
      if n == 0 then unit = nil end
    end)
  end
  if count > 0 and not unit then state = "No free black hole unit for the furnaces" return end
  if stock + count >= cfg.goal then state = "Goal reached, resting" return end
  -- spare rods -> furnace condensers, a few farms at a time, several stacks per tick
  local now = os.clock()
  local room, most, free = {}, 0, 0
  for _, n in ipairs(good) do
    local used = 0
    for slot in pairs(inside[n].list) do if slot < OUT then used = used + 1 end end
    room[n] = math.floor(math.min(cfg.speed * math.min(now - lastMove, 3), 42 - used) + 0.5)
    most, free = math.max(most, room[n]), free + 42 - used
  end
  crowded = free < #good * 21
  lastMove = now
  local goals = {}          -- one entry per stack, condensers take turns so they all get the same
  for i = 1, most do
    for _, n in ipairs(good) do if room[n] >= i then goals[#goals + 1] = n end end
  end
  local due = #goals
  if due == 0 then state = problem or "Furnace condensers are busy" return end
  if #farms == 0 then state = "No blaze rod farms found" lookAgain = math.min(lookAgain, now + 30) return end
  local pick, lists = {}, {}
  for _ = 1, math.min(#farms, math.ceil(due / 8)) do
    turn = turn % #farms + 1
    pick[#pick + 1] = farms[turn]
  end
  together(pick, function(n) lists[n] = call(n, "list") end)
  local jobs = {}
  for k, n in ipairs(pick) do
    if lists[n] then
      local have, slots = 0, {}
      for slot, i in pairs(lists[n]) do
        if slot >= OUT and i.name == ROD then have, slots[#slots + 1] = have + i.count, { slot, i.count } end
      end
      local f = seen[n] or {}
      seen[n] = f
      if f.at and now > f.at then
        local rate = math.max(0, have - f.left) / (now - f.at)
        f.rate = f.rate and f.rate * 0.6 + rate * 0.4 or rate
      end
      f.full, f.have, f.low, f.left, f.at = have >= FULL, have, have - 64 < RESERVE, have, now
      table.sort(slots, function(a, b) return a[2] > b[2] end)
      local share, plan = math.ceil((due - #jobs) / (#pick - k + 1)), have
      for _, q in ipairs(slots) do
        if share <= 0 or plan - q[2] < RESERVE then break end
        share, plan = share - 1, plan - q[2]
        jobs[#jobs + 1] = { n, q[1], f, goals[#jobs + 1] }
      end
    end
  end
  found = found * 0.9 + #jobs / due * 0.1
  together(jobs, function(q)
    local n = call(q[1], "pushItems", q[4], q[2]) or 0
    moved, q[3].left, took[q[4]] = moved + n, q[3].left - n, took[q[4]] + n
  end, math.min(8 * #good, 32))
  state = problem or "Making furnaces"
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
local function showFarms()
  term.setBackgroundColour(colours.black)
  term.clear()
  term.setCursorPos(1, 1)
  term.setTextColour(colours.yellow)
  term.write("FARMS: stacks inside, rods made per second")
  local best = 0
  for _, n in ipairs(farms) do best = math.max(best, seen[n] and seen[n].rate or 0) end
  local l = {}
  for _, n in ipairs(farms) do l[#l + 1] = n end
  table.sort(l, function(a, b)
    local x, y = seen[a] and seen[a].rate or 1e9, seen[b] and seen[b].rate or 1e9
    if x ~= y then return x < y end
    return a < b
  end)
  for i, n in ipairs(l) do
    if i > 45 then break end
    local f = seen[n] or {}
    term.setCursorPos(1 + math.floor((i - 1) / 15) * 17, 3 + (i - 1) % 15)
    term.setTextColour(not f.rate and colours.grey or f.full and colours.lime or f.rate < best / 2 and colours.red
      or f.low and colours.orange or colours.white)
    term.write(("%4s %2dst %s"):format(n:match("%d+$"), math.floor((f.have or 0) / 64),
      f.rate and (f.full and ">" or "") .. math.floor(f.rate + 0.5) .. "/s" or "..."))
  end
  term.setCursorPos(1, 18)
  term.setTextColour(colours.red) term.write("slow ")
  term.setTextColour(colours.orange) term.write("empty: we take it all ")
  term.setTextColour(colours.lime) term.write("full: has more")
  term.setCursorPos(1, 19)
  term.setTextColour(colours.grey)
  term.write("F = back")
  term.setTextColour(colours.white)
end
local function show()
  local now = os.clock()
  local t = {}
  for n, c in pairs(took) do t[n] = c end
  log[#log + 1] = { now, moved, made, t }
  while now - log[1][1] > WINDOW do table.remove(log, 1) end
  local span = now - log[1][1]
  local rods = span > 0 and (moved - log[1][2]) / span or 0
  local per = span >= 60 and (made - log[1][3]) / span * 60 or nil
  if page == "farms" then return showFarms() end
  local lows, makes = 0, 0
  for _, n in ipairs(farms) do
    local f = seen[n] or {}
    if f.low then lows = lows + 1 end
    makes = makes + (f.rate or 0)
  end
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
  line(13, "Farms", #farms .. " make " .. commas(makes) .. "/s" .. (lows > 0 and ", " .. lows .. " running low" or ""), lows > 0 and colours.orange)
  local each = {}
  for _, n in ipairs(makers) do each[#each + 1] = num(n) .. ": " .. short(span > 0 and (took[n] - log[1][4][n]) / span or 0) end
  line(14, "Condensers", #makers > 3 and #makers .. " take " .. commas(rods / #makers) .. "/s each" or table.concat(each, "  "))
  line(15, "Made", commas(made) .. " in " .. time(now - began) .. " since start")
  line(16, "Stored in", unit and "unit " .. num(unit) or "-")
  local behind = rods < cfg.speed * 64 * active * 0.85
  line(17, "Limited by", stock >= cfg.goal and "the goal" or found < 0.9 and "the farms"
    or cfg.speed < 20 and "factory speed " .. cfg.speed .. " (max 20)"
    or behind and not crowded and "this computer" or "the furnace condensers")
  term.setCursorPos(1, 18)
  term.setTextColour(state == "Making furnaces" and colours.lime or colours.orange)
  term.write(state:sub(1, 51))
  term.setCursorPos(1, 19)
  term.setTextColour(colours.grey)
  term.write("F = farm details   Hold Ctrl+T to stop")
  term.setTextColour(colours.white)
end
local function work()
  while true do
    local ok, err = pcall(step)
    if not ok then
      if tostring(err):find("Terminated") then error(err, 0) end
      state = tostring(err)
    end
    show()
    sleep(ok and 1 or 5)
  end
end
local function keyboard()
  while true do
    local _, c = os.pullEvent("char")
    if c:lower() == "f" then page = page == "main" and "farms" or "main" show() end
  end
end
parallel.waitForAny(work, keyboard)
