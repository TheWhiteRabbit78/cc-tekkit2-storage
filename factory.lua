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
if args[1] == "monitor" then      -- only needed when the monitor does not touch the computer
  cfg.monitor = args[2]
  save()
  print(args[2] and "Using monitor " .. args[2] or "Using the monitor next to the computer")
  return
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
local isMaker, took, added, wrong = {}, {}, {}, {}   -- took: rods each furnace condenser got
local info = {}             -- condensers that are neither farm nor furnace condenser, and what's in them
for _, n in ipairs(makers) do isMaker[n], took[n], added[n] = true, 0, os.clock() end
local lastMove, crowded, found, active = os.clock() - 1, false, 1, #makers   -- found: share of wanted stacks the farms had
local made = 0              -- furnaces stored since start
local seen = {}             -- per farm: rods it had, how many we left, when, and what it makes per second
local FULL = 42 * 64
local page = "main"
local unit, stock, product = nil, 0, cfg.product
local lookAgain, recount, looked = 0, 0, -99

local function findFarms()
  local new, other = {}, {}
  together(find("condenser_mk2_%d+$"), function(n)
    local i, c = output(n)
    if i and i.name == ROD then
      if not isMaker[n] then new[#new + 1] = n end
    else other[n] = i and c .. " " .. i.name:match("([^:]+)$") or "nothing yet" end
  end, 16)
  table.sort(new, function(a, b) return tonumber(num(a)) < tonumber(num(b)) end)
  farms, info = new, other
  lookAgain = os.clock() + 300
end
local function toggle(n)     -- add or remove a furnace condenser
  if isMaker[n] then
    for i, m in ipairs(makers) do if m == n then table.remove(makers, i) break end end
    isMaker[n], wrong[n], info[n] = nil, nil, info[n] or "just removed"
  else
    makers[#makers + 1], isMaker[n], took[n], added[n] = n, true, took[n] or 0, os.clock()
  end
  save()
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
  local makers = { unpack(makers) }   -- a tap can change the list while we work
  if #makers == 0 then state = "No furnace condenser chosen" return end
  local inside, good, problem, count = {}, {}, nil, 0
  together(makers, function(n)
    local item, c, l = output(n)
    inside[n] = { item = item, count = c, list = l }
  end, 16)
  for _, n in ipairs(makers) do
    local i = inside[n]
    wrong[n] = not i and "missing" or i.item and i.item.name == ROD and "makes rods" or nil
    if not i then problem = problem or "Condenser " .. num(n) .. " is missing, check its modem"
    elseif i.item and i.item.name == ROD then problem = problem or "Condenser " .. num(n) .. " makes blaze rods, set it to furnaces"
    else
      if i.item and not same(i.item) and (not product or #makers == 1) then
        product = { name = i.item.name, damage = i.item.damage or 0 }
        cfg.product, unit, looked = product, nil, -99
        save()
      end
      if i.item and not same(i.item) then
        wrong[n] = "makes " .. i.item.name:match("([^:]+)$")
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
  if cfg.paused then state, lastMove = "Paused", os.clock() return end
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
  -- every farm gets a visit every 3 seconds or so, that is plenty: it can hold 32 spare stacks
  for _ = 1, math.min(math.ceil(#farms / 3), math.ceil(due / 8)) do
    turn = turn % #farms + 1
    pick[#pick + 1] = farms[turn]
  end
  together(pick, function(n) lists[n] = call(n, "list") end, 16)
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
        if share <= 0 or q[2] < 32 or plan - q[2] < RESERVE then break end   -- no tiny stacks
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
local st = {}                -- the numbers on screen
local hist, histAt, histMoved = {}, os.clock(), 0
local STEP = 20             -- seconds per bar in the chart
local function stats()
  local now = os.clock()
  local t = {}
  for n, c in pairs(took) do t[n] = c end
  log[#log + 1] = { now, moved, made, t }
  while now - log[1][1] > WINDOW do table.remove(log, 1) end
  local span = now - log[1][1]
  st.rods = span > 0 and (moved - log[1][2]) / span or 0
  st.per = span >= 60 and (made - log[1][3]) / span * 60 or nil
  st.each, st.lows, st.makes, st.full = {}, 0, 0, 0
  for _, n in ipairs(makers) do
    local time = math.min(span, now - added[n])
    st.each[n] = time > 0 and (took[n] - (log[1][4][n] or 0)) / time or 0
  end
  for _, n in ipairs(farms) do
    local f = seen[n] or {}
    if f.low then st.lows = st.lows + 1 end
    if f.full then st.full = st.full + 1 end
    st.makes = st.makes + (f.rate or 0)
  end
  st.left = stock >= cfg.goal and "reached" or st.per and st.per > 0 and time((cfg.goal - stock) / st.per * 60) or "-"
  local behind = st.rods < cfg.speed * 64 * active * 0.85
  st.limit = cfg.paused and "you, it's paused" or stock >= cfg.goal and "the goal" or found < 0.9 and "the farms"
    or cfg.speed < 20 and "factory speed " .. cfg.speed .. " (max 20)"
    or behind and not crowded and "this computer" or "the furnace condensers"
  if now - histAt >= STEP then
    hist[#hist + 1] = (moved - histMoved) / (now - histAt) * ROD_EMC
    histAt, histMoved = now, moved
    if #hist > 200 then table.remove(hist, 1) end
  end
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
local function showMain()
  term.setBackgroundColour(colours.black)
  term.clear()
  term.setCursorPos(1, 1)
  term.setTextColour(colours.yellow)
  term.write("FACTORY: blaze rods > RM furnaces")
  line(3, "In storage", commas(stock) .. " of " .. commas(cfg.goal), colours.lime)
  local p = math.min(1, stock / cfg.goal)
  local per, rods, lows, makes = st.per, st.rods, st.lows, st.makes
  term.setCursorPos(1, 4)
  term.setBackgroundColour(colours.green) term.write((" "):rep(math.floor(p * 40)))
  term.setBackgroundColour(colours.grey) term.write((" "):rep(40 - math.floor(p * 40)))
  term.setBackgroundColour(colours.black)
  term.setTextColour(colours.white) term.write((" %.1f%%"):format(p * 100))
  line(6, "Per minute", per and ("%.1f furnaces"):format(per) or "measuring...")
  line(7, "Per hour", per and commas(per * 60) .. " furnaces" or "-")
  line(8, "Per day", per and commas(per * 1440) .. " furnaces" or "-")
  line(9, "Goal in", st.left)
  line(11, "Rods", commas(rods) .. " per second")
  line(12, "EMC", short(rods * ROD_EMC) .. " per second")
  line(13, "Farms", #farms .. " make " .. commas(makes) .. "/s" .. (lows > 0 and ", " .. lows .. " running low" or ""), lows > 0 and colours.orange)
  local each = {}
  for _, n in ipairs(makers) do each[#each + 1] = num(n) .. ": " .. short(st.each[n]) end
  line(14, "Condensers", #makers > 3 and #makers .. " take " .. commas(rods / #makers) .. "/s each" or table.concat(each, "  "))
  line(15, "Made", commas(made) .. " in " .. time(os.clock() - began) .. " since start")
  line(16, "Stored in", unit and "unit " .. num(unit) or "-")
  line(17, "Limited by", st.limit)
  term.setCursorPos(1, 18)
  term.setTextColour(state == "Making furnaces" and colours.lime or colours.orange)
  term.write(state:sub(1, 51))
  term.setCursorPos(1, 19)
  term.setTextColour(colours.grey)
  term.write("F = farm details   Hold Ctrl+T to stop")
  term.setTextColour(colours.white)
end

-- ---------- monitor ----------
local mon, monName, W, H, drawn
local buttons, tab, pageNo = {}, "overview", 1
local T, F, B               -- one table of characters per row: text, text colour, background
local function findMonitor()
  local best, size
  for _, n in ipairs(cfg.monitor and { cfg.monitor } or { "top", "left", "right", "front", "back", "bottom" }) do
    if peripheral.getType(n) == "monitor" then
      local m = peripheral.wrap(n)
      for _, scale in ipairs({ 2, 1.5, 1, 0.5 }) do
        m.setTextScale(scale)
        local w, h = m.getSize()
        if w >= 57 and h >= 30 or scale == 0.5 then
          if not best or w * h * scale * scale > size then best, monName, W, H, size = m, n, w, h, w * h * scale * scale end
          break
        end
      end
    end
  end
  mon, drawn = best, {}
  if mon and mon.setPaletteColour then
    for c, v in pairs({ [colours.black] = 0x11151B, [colours.grey] = 0x2A323D, [colours.lightGrey] = 0x94A0AE, [colours.white] = 0xF0F3F6,
      [colours.lime] = 0x5BD075, [colours.green] = 0x2C8C48, [colours.red] = 0xE05555, [colours.orange] = 0xF0A040,
      [colours.yellow] = 0xF5C842, [colours.cyan] = 0x38A8C8 }) do mon.setPaletteColour(c, v) end
  end
end
local function put(x, y, text, f, b)
  if y < 1 or y > H then return end
  for i = 1, #text do
    local c = x + i - 1
    if c >= 1 and c <= W then
      T[y][c] = text:sub(i, i)
      F[y][c] = f or "0"
      if b then B[y][c] = b end
    end
  end
end
local function box(x, y, w, h, b) for r = y, y + h - 1 do put(x, r, (" "):rep(w), "0", b) end end
local function button(x, y, text, f, b, act)     -- 3 rows high, returns where the next one goes
  box(x, y, #text + 2, 3, b)
  put(x + 1, y + 1, text, f)
  buttons[#buttons + 1] = { x, y, x + #text + 1, y + 2, act }
  return x + #text + 3
end
local function bar(x, y, w, part, colour)
  put(x, y, (" "):rep(w), "0", "7")
  put(x, y, (" "):rep(math.floor(w * math.max(0, math.min(1, part)) + 0.5)), "0", colour)
end
local function drawOverview()
  put(2, 7, "In storage", "8")
  put(14, 7, commas(stock), "5")
  local goal = "of " .. commas(cfg.goal) .. (" (%.1f%%)"):format(math.min(1, stock / cfg.goal) * 100)
  put(15 + #commas(stock), 7, goal, "0")
  local left = st.left == "-" and "" or st.left == "reached" and "goal reached" or "goal in " .. st.left
  put(W - #left, 7, left, "4")
  bar(2, 8, W - 2, stock / cfg.goal, "d")
  bar(2, 9, W - 2, stock / cfg.goal, "d")
  local half = math.floor(W / 2) + 1
  for i, q in ipairs({
    { "Per minute", st.per and ("%.1f furnaces"):format(st.per) or "measuring..." }, { "EMC", short(st.rods * ROD_EMC) .. " per second" },
    { "Per hour", st.per and commas(st.per * 60) or "-" }, { "Rods", commas(st.rods) .. " per second" },
    { "Per day", st.per and commas(st.per * 1440) or "-" }, { "Farms", #farms .. " make " .. commas(st.makes) .. "/s" },
    { "Made", commas(made) .. " in " .. time(os.clock() - began) }, { "Condensers", #makers .. " in use" },
  }) do
    local x, y = i % 2 == 1 and 2 or half, 11 + math.floor((i - 1) / 2)
    put(x, y, q[1], "8")
    put(x + 12, y, q[2], "0")
  end
  put(2, 15, "Limited by", "8")
  put(14, 15, st.limit, "1")
  -- chart
  local top, low = 18, H - 5
  if low - top >= 3 then
    local n = math.min(#hist, W - 2)
    put(2, 17, "EMC per second, last " .. math.max(1, math.floor(n * STEP / 60 + 0.5)) .. " min", "8")
    local most = 1
    for i = #hist - n + 1, #hist do most = math.max(most, hist[i]) end
    if n > 0 then local t = "top " .. short(most) put(W - #t, 17, t, "9") end
    box(2, top, W - 2, low - top + 1, "7")
    for i = 1, n do
      local v = math.floor(hist[#hist - n + i] / most * (low - top + 1) * 3 + 0.5)
      for r = 0, math.floor(v / 3) - 1 do put(W - 1 - n + i, low - r, " ", "0", "9") end
      if v % 3 > 0 then put(W - 1 - n + i, low - math.floor(v / 3), v % 3 == 1 and "\143" or "\131", "7", "9") end
    end
  end
  -- goal and speed
  local function goalBy(d) return function() cfg.goal = math.max(100, cfg.goal + d) save() end end
  local function speedBy(d) return function() cfg.speed = math.max(1, math.min(20, cfg.speed + d)) save() end end
  local y = H - 2
  put(2, y + 1, "Goal", "8")
  local x = 7
  if W >= 70 then x = button(x, y, "-10k", "0", "7", goalBy(-10000)) end
  x = button(x, y, "-1k", "0", "7", goalBy(-1000))
  put(x, y + 1, commas(cfg.goal), "0")
  x = button(x + #commas(cfg.goal) + 1, y, "+1k", "0", "7", goalBy(1000))
  if W >= 70 then x = button(x, y, "+10k", "0", "7", goalBy(10000)) end
  x = W - 15
  put(x - 6, y + 1, "Speed", "8")
  x = button(x, y, " - ", "0", "7", speedBy(-1))
  put(x, y + 1, tostring(cfg.speed), "0")
  button(x + 3, y, " + ", "0", "7", speedBy(1))
end
local function tiles(list, top, draw)            -- tiles of 18x3, with pages when they don't fit
  local cols = math.floor((W - 1) / 19)
  local per = cols * math.floor((H - 3 - top) / 4)
  local pages = math.max(1, math.ceil(#list / per))
  pageNo = math.min(pageNo, pages)
  for i = 1, per do
    local n = list[(pageNo - 1) * per + i]
    if n then draw(n, 2 + (i - 1) % cols * 19, top + math.floor((i - 1) / cols) * 4) end
  end
  if pages > 1 then
    local x = button(W - 20, H - 2, " < ", "0", "7", function() pageNo = math.max(1, pageNo - 1) end)
    put(x, H - 1, pageNo .. "/" .. pages, "0")
    button(W - 5, H - 2, " > ", "0", "7", function() pageNo = pageNo + 1 end)
  end
end
local function search() lookAgain = 0 end
local function drawFarms()
  put(2, 7, #farms .. " farms make " .. commas(st.makes) .. " rods per second, " .. st.full .. " full, " .. st.lows .. " empty", "0")
  local best = 0
  for _, n in ipairs(farms) do best = math.max(best, seen[n] and seen[n].rate or 0) end
  tiles(farms, 9, function(n, x, y)
    local f = seen[n] or {}
    local c = not f.rate and "8" or f.full and "5" or f.rate < best / 2 and "e" or f.low and "1" or "0"
    box(x, y, 18, 3, "7")
    put(x + 1, y, num(n), "8")
    local rate = f.rate and (f.full and ">" or "") .. math.floor(f.rate + 0.5) .. "/s" or "..."
    put(x + 17 - #rate, y, rate, c)
    put(x + 1, y + 1, (" "):rep(16), "0", "f")
    put(x + 1, y + 1, (" "):rep(math.floor((f.have or 0) / FULL * 16 + 0.5)), "0", c == "0" and "9" or c)
    put(x + 1, y + 2, math.floor((f.have or 0) / 64) .. " of 42 stacks", "8")
  end)
  button(2, H - 2, lookAgain == 0 and "Looking..." or "Find new", "0", "7", search)
  local x = 16
  for _, q in ipairs({ { "full", "5" }, { "empty", "1" }, { "slow", "e" } }) do put(x, H - 1, q[1], q[2]) x = x + #q[1] + 2 end
end
local function drawCondensers()
  local list = {}
  for _, n in ipairs(makers) do list[#list + 1] = n end
  for n in pairs(info) do if not isMaker[n] then list[#list + 1] = n end end
  table.sort(list, function(a, b)
    if isMaker[a] ~= isMaker[b] then return isMaker[a] or false end
    return tonumber(num(a)) < tonumber(num(b))
  end)
  put(2, 7, #makers .. " furnace condensers in use. Tap one to add or remove it.", "0")
  tiles(list, 9, function(n, x, y)
    local on = isMaker[n]
    local r, note = on and commas(st.each[n] or 0) .. "/s" or "off", wrong[n] or on and "" or info[n]
    box(x, y, 18, 3, on and (wrong[n] and "e" or "d") or "7")
    put(x + 1, y, num(n), on and "0" or "8")
    put(x + 17 - #r, y, r, on and "0" or "8")
    if on and not wrong[n] then
      put(x + 1, y + 1, (" "):rep(16), "0", "f")
      put(x + 1, y + 1, (" "):rep(math.floor(math.min(1, (st.each[n] or 0) / 1280) * 16 + 0.5)), "0", "5")
      put(x + 1, y + 2, math.floor((st.each[n] or 0) / 12.8 + 0.5) .. "% used", "0")
    else put(x + 1, y + 1, note:sub(1, 16), on and "0" or "8") end
    buttons[#buttons + 1] = { x, y, x + 17, y + 2, function() toggle(n) end }
  end)
  button(2, H - 2, lookAgain == 0 and "Looking..." or "Find new", "0", "7", search)
end
local function drawMonitor()
  if not mon then return end
  buttons, T, F, B = {}, {}, {}, {}
  for y = 1, H do
    T[y], F[y], B[y] = {}, {}, {}
    for x = 1, W do T[y][x], F[y][x], B[y][x] = " ", "0", "f" end
  end
  box(1, 1, W, 3, "7")
  local x = 1
  for _, q in ipairs({ { "overview", "Overview" }, { "farms", "Farms" }, { "condensers", "Condensers" } }) do
    x = button(x, 1, " " .. q[2] .. " ", tab == q[1] and "f" or "0", tab == q[1] and "4" or "7", function() tab, pageNo = q[1], 1 end)
  end
  button(W - 6, 1, cfg.paused and " OFF " or " ON  ", "0", cfg.paused and "e" or "d", function() cfg.paused = not cfg.paused or nil save() end)
  put(2, 5, state:sub(1, W - 2), state == "Making furnaces" and "5" or "1");
  (tab == "farms" and drawFarms or tab == "condensers" and drawCondensers or drawOverview)()
  for y = 1, H do
    local t, f, b = table.concat(T[y]), table.concat(F[y]), table.concat(B[y])
    if drawn[y] ~= t .. f .. b then       -- only send rows that changed
      mon.setCursorPos(1, y)
      mon.blit(t, f, b)
      drawn[y] = t .. f .. b
    end
  end
end
local onMonitor = term.current and term.current().setTextScale   -- started with "monitor top factory"
local function show()
  if not st.rods then stats() end
  if not (onMonitor and mon) then if page == "farms" then showFarms() else showMain() end end
  if not pcall(drawMonitor) then mon = nil end      -- monitor was broken or changed, found again at the next round
end
local function work()
  while true do
    local ok, err = pcall(step)
    if not ok then
      if tostring(err):find("Terminated") then error(err, 0) end
      state = tostring(err)
    end
    stats()
    if not mon then pcall(findMonitor) end
    show()
    sleep(ok and 1 or 5)
  end
end
local function keyboard()
  while true do
    local e, a, x, y = os.pullEvent()
    if e == "char" and a:lower() == "f" then page = page == "main" and "farms" or "main" show()
    elseif e == "monitor_resize" and a == monName and mon then
      -- setting the text size sends this too, so only search again when the size is really different
      local ok, w, h = pcall(mon.getSize)
      if ok and w == W and h == H then drawn = {} show() else mon = nil end
    elseif e == "peripheral_detach" and a == monName then mon = nil
    elseif e == "peripheral" and peripheral.getType(a) == "monitor" then mon = nil
    elseif e == "monitor_touch" and a == monName and mon then
      for _, b in ipairs(buttons) do
        if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then
          b[5]()
          stats()
          show()
          break
        end
      end
    end
  end
end
parallel.waitForAny(work, keyboard)
