-- storage: icon screen + inventory sorter for black hole units
-- Run: storage          Stop: hold Ctrl+T
local HOTBAR = 9                                  -- slots 1-9 are never auto-taken
local SKIP = { ["minecraft:tripwire_hook"] = true } -- crate keys are never auto-taken
local STATE = ".storage_state"
-- server load: units are only fully checked this often (seconds); our own moves show up at once
local SCAN, SCAN_OFFLINE, BATCH = 30, 120, 16
local DIR = fs.getDir(shell.getRunningProgram())
local DATA = dofile("/" .. fs.combine(DIR, "icons.lua"))
local PAL, GRAY, ICONS = DATA.pal, DATA.gray, DATA.icons
local BG, WHITE, GREEN, BLUE = 0, 1, 2, 3
local MODS = { ic2="IC2", logisticspipes="Logistics", minecraft="Vanilla", projecte="ProjectE",
  projectred="ProjectRed", gravisuit="GraviSuit", thermalexpansion="Thermal", thermalfoundation="Thermal",
  buildcraft="BuildCraft", industrialforegoing="Industrial", railcraft="Railcraft" }

-- items whose name doesn't come through from the game: id:damage -> name
local NAMES = {}
for i, n in ipairs({ "Item Responder", "Dynamic Item Responder", "Item Overflow Responder", "Item Terminator",
  "Item Extractor", "Item Broadcaster", "Item Stock Keeper", "Item Crafting", "Item Crafting Extension" }) do
  NAMES["routing_chip:" .. (i - 1)] = n .. " Chip"
end

-- ---------- setup ----------
local mon, monName, best = nil, nil, 0
for _, n in ipairs(peripheral.getNames()) do
  if peripheral.getType(n) == "monitor" then
    local m = peripheral.wrap(n)
    if m.isColour() then
      m.setTextScale(0.5)
      local w, h = m.getSize()
      if w * h > best then mon, monName, best = m, n, w * h end
    end
  end
end
if not mon then error("No advanced monitor found", 0) end

local SIDES = { top=true, bottom=true, left=true, right=true, front=true, back=true }
local man
for _, n in ipairs(peripheral.getNames()) do
  if not SIDES[n] and n:find("manipulator") then man = n end
end
if not man then error("Manipulator is not on the wired network", 0) end

local st = { auto = true, held = {}, amount = 64 }
if fs.exists(STATE) then
  local f = fs.open(STATE, "r")
  local ok, t = pcall(textutils.unserialize, f.readAll())
  f.close()
  if ok and type(t) == "table" then
    st.auto = t.auto ~= false
    st.held = type(t.held) == "table" and t.held or {}
    st.amount = t.amount or 64
  end
end
local function save()
  local f = fs.open(STATE, "w")
  if f then f.write(textutils.serialize(st)) f.close() end
end

local items, order = {}, {}          -- items[key] = {units, stored, mod, tag, name, ...}
local meta = {}                      -- names, kept between scans
local you, inv, invOk = {}, {}, false
local freeUnits, unitTotal = {}, 0
local filter, page, moreOpen = "All", 1, false
local msg, msgUntil = nil, 0
local queue = {}
local ready = false

local function key(i) return i.name .. ":" .. (i.damage or 0) .. ":" .. (i.nbtHash or "") end
local function say(t) msg, msgUntil = t, os.clock() + 6 os.queueEvent("st_draw") end
local function commas(n)
  local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""))
end
local function modOf(id)
  local m = id:match("^([^:]+)") or "?"
  m = m:match("^projectred") or m:match("^buildcraft") or m:match("^railcraft") or m
  return MODS[m] or (m:sub(1, 1):upper() .. m:sub(2)), m
end

-- "High Voltage Solar Panel (HV)" -> "HV", "Solar Panel"
local function label(name)
  local tier = name:match("%((%u%u?V)%)%s*$")
  if tier then
    name = name:gsub("%s*%(%u%u?V%)%s*$", ""):gsub("^%a+ Voltage ", ""):gsub("^%a+ Electric ", "")
    return tier, name
  end
  local mk = name:match("^Logistics Chassis ([Mm][Kk]%d)$")
  if mk then return mk, "Logistics Chassis" end
  for _, tail in ipairs({ "Logistics Pipe", "Module", "Upgrade", "Chip" }) do
    local head, more = name:match("^(.+) " .. tail .. "(.*)$")
    if head and #more <= 4 then
      if #head <= 17 then return head, tail .. more end
      local a, b = head:match("^(%S+) (.+)$")
      if a then return a, b .. " " .. tail .. more end
    end
  end
  return nil, name
end

-- ---------- talking to the units ----------
local function together(list, fn)
  local i = 1
  while i <= #list do
    local jobs = {}
    for j = i, math.min(i + BATCH - 1, #list) do jobs[#jobs + 1] = function() pcall(fn, list[j]) end end
    parallel.waitForAll(unpack(jobs))
    i = i + BATCH
  end
end

local function scanUnits()
  local names, lists = {}, {}
  for _, n in ipairs(peripheral.getNames()) do
    if n:find("black_hole") and not SIDES[n] then names[#names + 1] = n end
  end
  table.sort(names)
  together(names, function(n) lists[n] = peripheral.call(n, "list") end)
  local new, free, need = {}, {}, {}
  for _, n in ipairs(names) do
    local l = lists[n]
    if l then
      local any = false
      for slot, i in pairs(l) do
        if (i.count or 0) > 0 then
          any = true
          local k = key(i)
          local t = new[k]
          if not t then
            t = { key = k, id = i.name, damage = i.damage or 0, stored = 0, units = {} }
            new[k] = t
            if not meta[k] then need[#need + 1] = { k = k, unit = n, slot = slot, i = i } end
          end
          t.stored = t.stored + i.count
          t.units[#t.units + 1] = { name = n, slot = slot, count = i.count }
        end
      end
      if not any then free[#free + 1] = n end
    end
  end
  together(need, function(q)
    local m = peripheral.call(q.unit, "getItemMeta", q.slot)
    if not m then return end
    local name = m.displayName or q.i.name
    local fixed = NAMES[q.i.name:match("([^:]+)$") .. ":" .. (q.i.damage or 0)]
    if fixed then name = fixed
    elseif name:find("^item%.") or name:find("^tile%.") then
      name = q.i.name:match("([^:%.]+)$") .. " " .. (q.i.damage or 0)
    end
    name = name:gsub("\194?\167.", "")
    local mod, raw = modOf(q.i.name)
    local tag, short = label(name)
    meta[q.k] = { full = name, mod = mod, tag = tag, name = short, max = m.maxCount or 64,
      icon = ICONS[(raw .. "|" .. name):lower()] }
  end)
  order = {}
  for k, t in pairs(new) do
    local m = meta[k] or { full = t.id, mod = modOf(t.id), name = t.id:match("([^:]+)$"), max = 64 }
    for a, b in pairs(m) do t[a] = b end
    order[#order + 1] = t
  end
  table.sort(order, function(a, b)
    if a.full:lower() ~= b.full:lower() then return a.full:lower() < b.full:lower() end
    return a.key < b.key
  end)
  items, freeUnits, unitTotal = new, free, #names
end

local gone = {}                      -- when a held item was last seen on you
local function getInv() return peripheral.call(man, "getInventory") end
local function scanYou()
  local ok, l = pcall(function() return getInv().list() end)
  invOk = ok and type(l) == "table"
  if not invOk then return false end
  inv, you = l, {}
  for _, i in pairs(l) do you[key(i)] = (you[key(i)] or 0) + i.count end
  -- a hold ends once you've carried none of the item for a few seconds
  for k in pairs(st.held) do
    if you[k] then gone[k] = nil
    elseif not gone[k] then gone[k] = os.clock()
    elseif os.clock() - gone[k] > 5 then st.held[k], gone[k] = nil, nil save() end
  end
  return true
end

-- move matching items from you into their unit; want() returns how many may go
local function push(want)
  local handle, total = getInv(), 0
  for slot, i in pairs(inv) do
    local t = items[key(i)]
    local left = t and math.min(want(slot, i, t) or 0, i.count) or 0
    if left > 0 then
      for _, u in ipairs(t.units) do
        local n = handle.pushItems(u.name, slot, left) or 0
        total, t.stored, u.count, left = total + n, t.stored + n, u.count + n, left - n
        you[t.key] = (you[t.key] or 0) - n
        if left <= 0 then break end
      end
    end
  end
  return total
end

-- st.held[key] = how many you keep: what you carried right after taking. Anything above that is stored.
local function autoTake()
  return push(function(slot, i, t)
    if slot <= HOTBAR or SKIP[i.name] then return 0 end
    return (you[t.key] or 0) - (st.held[t.key] or 0)
  end)
end

local act = {}
function act.take(k, amount)
  local t = items[k]
  if not t then return end
  if not invOk then return say("Can't reach your inventory") end
  local want, got, spare = math.min(amount or st.amount, t.max > 1 and 64 or 1), 0, false
  local handle = getInv()
  for _, u in ipairs(t.units) do
    while got < want and u.count > 1 do -- the last one stays, so the unit remembers its item
      spare = true
      local n = handle.pullItems(u.name, u.slot, math.min(want - got, u.count - 1, t.max)) or 0
      if n == 0 then break end
      got, u.count, t.stored = got + n, u.count - n, t.stored - n
    end
  end
  if got > 0 then
    st.held[k] = (you[k] or 0) + got -- so auto-take can't grab it back
    save()
    say("Took " .. got .. "x " .. t.full)
  elseif spare then say("Your inventory is full")
  else say("Only 1 left. It stays so the unit remembers its item") end
end
function act.store(k)
  local t = items[k]
  if not t then return end
  scanYou()
  local n = push(function(_, i, x) return x.key == k and i.count or 0 end)
  if n > 0 then st.held[k] = nil save() end
  say(n > 0 and ("Stored " .. n .. "x " .. t.full) or "Nothing was stored")
end
function act.storeAll()
  scanYou()
  local n = push(function(slot, i) return slot > HOTBAR and not SKIP[i.name] and i.count or 0 end)
  st.held = {}
  save()
  say("Stored " .. commas(n) .. " items (hotbar left alone)")
end
function act.learn()
  scanUnits()
  if not scanYou() then return say("Can't reach your inventory") end
  local handle, new, skipped, short = getInv(), 0, 0, 0
  local done = {}
  for slot, i in pairs(inv) do
    local k = key(i)
    if slot > HOTBAR and not SKIP[i.name] and not items[k] and not done[k] then
      done[k] = true
      local ok, m = pcall(handle.getItemMeta, slot)
      if not ok or not m or (m.maxCount or 1) <= 1 then skipped = skipped + 1
      elseif #freeUnits == 0 then short = short + 1
      else
        local n = handle.pushItems(table.remove(freeUnits, 1), slot) or 0
        if n > 0 then new = new + 1 else skipped = skipped + 1 end
      end
    end
  end
  scanUnits()
  say("Learned " .. new .. " new, skipped " .. skipped .. (short > 0 and (", need " .. short .. " more empty units") or ""))
end

-- ---------- drawing ----------
local W, H, buf, shown, hot
local function clear()
  buf, hot = {}, {}
  for y = 1, H do
    local r = { t = {}, f = {}, b = {} }
    for x = 1, W do r.t[x], r.f[x], r.b[x] = " ", WHITE, BG end
    buf[y] = r
  end
end
local function put(x, y, s, fg, bg)
  local r = buf[y]
  if not r then return end
  for i = 1, #s do
    local c = x + i - 1
    if c >= 1 and c <= W then
      r.t[c], r.f[c] = s:sub(i, i), fg or WHITE
      if bg then r.b[c] = bg end
    end
  end
end
local function zone(x, y, w, h, fn) hot[#hot + 1] = { x, y, x + w - 1, y + h - 1, fn } end
local function button(x, y, s, on, fn)
  s = " " .. s .. " "
  put(x, y, s, on == GREEN and BG or WHITE, on or GRAY)
  zone(x, y, #s, 1, fn)
  return x + #s + 1
end
local HEX = "0123456789abcdef"
local function flush()
  for y = 1, H do
    local r, f, b = buf[y], {}, {}
    for x = 1, W do
      f[x] = HEX:sub(r.f[x] + 1, r.f[x] + 1)
      b[x] = HEX:sub(r.b[x] + 1, r.b[x] + 1)
    end
    local t = table.concat(r.t)
    f, b = table.concat(f), table.concat(b)
    if shown[y] ~= t .. f .. b then
      shown[y] = t .. f .. b
      mon.setCursorPos(1, y)
      mon.blit(t, f, b)
    end
  end
end

local ALPHA, n = {}, 0
for c = 33, 126 do
  if c ~= 34 and c ~= 92 and c ~= 93 then ALPHA[c] = n n = n + 1 end
end
local function icon(x, y, data)
  if not data then
    for r = 1, 9 do put(x + 2, y + r, (" "):rep(12), WHITE, GRAY) end
    return put(x + 7, y + 5, "?", WHITE)
  end
  local p = 1
  for r = 0, 10 do
    local row = buf[y + r]
    for c = 0, 15 do
      local v = ALPHA[data:byte(p)] * 91 + ALPHA[data:byte(p + 1)]
      p = p + 2
      row.t[x + c] = string.char(128 + v % 32)
      row.f[x + c] = math.floor(v / 32) % 16
      row.b[x + c] = math.floor(v / 512)
    end
  end
end

local function visible()
  if filter == "All" then return order end
  local l = {}
  for _, t in ipairs(order) do if t.mod == filter then l[#l + 1] = t end end
  return l
end
local TW, TH = 20, 16
local function mid(x, w, s) return x + math.max(0, math.floor((w - #s) / 2)) end

local function tile(x, y, t)
  local w = TW - 1
  icon(x + 1, y, t.icon)
  if t.tag then
    local tag = " " .. t.tag .. " "
    if #tag + 1 + #t.name <= w then
      local s = mid(x, w, tag .. " " .. t.name)
      put(s, y + 11, tag, WHITE, BLUE)
      put(s + #tag + 1, y + 11, t.name)
    else
      put(mid(x, w, tag), y + 11, tag:sub(1, w), WHITE, BLUE)
      put(mid(x, w, t.name), y + 12, t.name:sub(1, w))
    end
  else
    local a, b = t.name, nil
    if #a > w then
      local cut = w
      for i = w, 2, -1 do if a:sub(i, i) == " " then cut = i break end end
      a, b = t.name:sub(1, cut):gsub("%s+$", ""), t.name:sub(cut + 1)
    end
    put(mid(x, w, a), y + 11, a)
    if b then put(mid(x, w, b), y + 12, b:sub(1, w)) end
  end
  local c = commas(t.stored)
  put(mid(x, w, c), y + 13, c, GREEN)
  local k = t.key
  zone(x, y, w, 14, function() queue[#queue + 1] = { "take", k } end)
  if you[k] then
    local s = "Store " .. commas(you[k])
    if st.held[k] and st.auto then s = s .. " (held)" end
    put(x, y + 14, (" "):rep(w), BG, GREEN)
    put(mid(x, w, s), y + 14, s, BG, GREEN)
    zone(x, y + 14, w, 1, function() queue[#queue + 1] = { "store", k } end)
  end
end

local function setFilter(m) return function() filter, page, moreOpen = m, 1, false end end
local function draw()
  W, H = mon.getSize()
  clear()
  put(1, 1, (" "):rep(W), WHITE, BLUE)
  put(2, 1, "STORAGE", WHITE, BLUE)
  local info = #order .. " items, " .. #freeUnits .. " free units"
  put(W - #info, 1, info, WHITE, BLUE)
  -- mod buttons: most item types first
  local count, mods = {}, {}
  for _, t in ipairs(order) do
    if not count[t.mod] then mods[#mods + 1] = t.mod end
    count[t.mod] = (count[t.mod] or 0) + 1
  end
  table.sort(mods, function(a, b) if count[a] ~= count[b] then return count[a] > count[b] end return a < b end)
  local auto = " Auto-take: " .. (st.auto and "ON " or "OFF") .. " "
  local x, limit, i = button(2, 2, "All", filter == "All" and BLUE, setFilter("All")), W - #auto - 11, 1
  while mods[i] and x + #mods[i] + 2 <= limit do
    x = button(x, 2, mods[i], filter == mods[i] and BLUE, setFilter(mods[i]))
    i = i + 1
  end
  local rest = {}
  for j = i, #mods do rest[#rest + 1] = mods[j] end
  if #rest > 0 then
    local inRest = false
    for _, m in ipairs(rest) do inRest = inRest or m == filter end
    button(x, 2, "More...", (moreOpen or inRest) and BLUE, function() moreOpen = not moreOpen end)
  end
  put(W - #auto, 2, auto, st.auto and BG or WHITE, st.auto and GREEN or GRAY)
  zone(W - #auto, 2, #auto, 1, function() st.auto = not st.auto save() say("Auto-take is " .. (st.auto and "on" or "off")) end)
  put(2, 3, "Take")
  x = 7
  for _, n in ipairs({ 1, 16, 64 }) do
    x = button(x, 3, tostring(n), st.amount == n and BLUE, function() st.amount = n save() end)
  end
  button(W - 12, 3, "Store all", nil, function() queue[#queue + 1] = { "storeAll" } end)
  button(W - 24, 3, "Learn new", nil, function() queue[#queue + 1] = { "learn" } end)

  if moreOpen and #rest > 0 then
    local cx, cy = 2, 5
    for _, m in ipairs(rest) do
      if cx + #m + 2 > W then cx, cy = 2, cy + 2 end
      cx = button(cx, cy, m .. " (" .. count[m] .. ")", filter == m and BLUE, setFilter(m))
    end
    return flush()
  end

  local cols, rows = math.max(1, math.floor((W + 1) / TW)), math.max(1, math.floor((H - 5) / TH))
  local left = 1 + math.max(0, math.floor((W + 1 - cols * TW) / 2))
  local rowH = TH + math.min(3, math.max(0, math.floor((H - 5 - rows * TH) / rows)))
  local list = visible()
  local pages = math.max(1, math.ceil(#list / (cols * rows)))
  page = math.max(1, math.min(page, pages))
  if not ready then put(2, 6, "Reading the units...") end
  for s = 0, cols * rows - 1 do
    local t = list[(page - 1) * cols * rows + s + 1]
    if t then tile(left + (s % cols) * TW, 5 + math.floor(s / cols) * rowH, t) end
  end
  if pages > 1 then
    button(2, H, "< Prev", nil, function() page = page > 1 and page - 1 or pages end)
    button(W - 8, H, "Next >", nil, function() page = page < pages and page + 1 or 1 end)
  end
  local foot = "Page " .. page .. " of " .. pages
  if ready and not invOk then foot = "Can't reach your inventory" end
  if msg and os.clock() < msgUntil then foot = msg end
  foot = foot:sub(1, W - 22)
  put(mid(1, W, foot), H, foot)
  flush()
end

-- ---------- loops ----------
local function touches()
  while true do
    local e, a, b, c = os.pullEvent()
    if e == "monitor_touch" and a == monName and hot then
      for i = #hot, 1, -1 do
        local z = hot[i]
        if b >= z[1] and c >= z[2] and b <= z[3] and c <= z[4] then z[5]() os.queueEvent("st_draw") break end
      end
    elseif e == "monitor_resize" and a == monName then
      mon.setTextScale(0.5) shown = {} os.queueEvent("st_draw")
    elseif e == "char" and (a == "l" or a == "L") then queue[#queue + 1] = { "learn" }
    elseif e == "char" and (a == "a" or a == "A") then
      st.auto = not st.auto save() say("Auto-take is " .. (st.auto and "on" or "off"))
    end
  end
end
local function painter()
  while true do
    draw()
    local t = os.startTimer(2)
    while true do
      local e, id = os.pullEvent()
      if e == "st_draw" or (e == "timer" and id == t) then break end
    end
  end
end

-- ---------- pocket computer ----------
local PROTO = "cc-storage"
local radioOn = false
local function openRadio()
  radioOn = false
  for side in pairs(SIDES) do
    if peripheral.getType(side) == "modem" and peripheral.call(side, "isWireless") then
      rednet.open(side)
      radioOn = true
    end
  end
end
local listText, rev = nil, os.time() * 1000
local function reply(id, note, haveRev)
  local l = {}
  for _, t in ipairs(order) do
    l[#l + 1] = table.concat({ t.key, t.tag or "", t.name, t.mod, t.stored, you[t.key] or 0 }, "\t")
  end
  l = table.concat(l, "\n")
  if l ~= listText then listText, rev = l, rev + 1 end
  rednet.send(id, { t = "state", rev = rev, list = haveRev ~= rev and l or nil, auto = st.auto,
    free = #freeUnits, reach = invOk, note = note }, PROTO)
end
local ALLOWED = { take = true, store = true, storeAll = true, learn = true, auto = true }
function act.auto(on)
  st.auto = on and true or false
  save()
  say("Auto-take is " .. (st.auto and "on" or "off"))
end
local function radio()
  openRadio()
  while true do
    local e, id, m, proto = os.pullEvent()
    if e == "rednet_message" and proto == PROTO and type(m) == "table" then
      if m.t == "get" and ready then reply(id, nil, m.rev)
      elseif ALLOWED[m.t] and #queue < 20 then
        local n = tonumber(m.n)
        queue[#queue + 1] = { m.t, m.a, n and math.max(1, math.min(64, math.floor(n))) or nil, from = id }
        os.queueEvent("st_work")
      end
    elseif e == "peripheral" or e == "peripheral_detach" then openRadio() end
  end
end

local function terminal()
  term.clear() term.setCursorPos(1, 1)
  print("Storage is running on the monitor.")
  print("Units: " .. unitTotal .. "  Items: " .. #order .. "  Free: " .. #freeUnits)
  print("Pocket: " .. (radioOn and "ready" or "put an ender modem on this computer"))
  print("A = auto-take on/off, L = learn new, Ctrl+T = stop")
  local l = {}
  for _, t in ipairs(order) do if not t.icon then l[#l + 1] = t.full .. " [" .. t.id .. ":" .. t.damage .. "]" end end
  if #l > 0 then
    print("No icon yet for:")
    for _, s in ipairs(l) do print(" " .. s) end
  end
end
local function worker()
  local nextScan, lastErr, seen = 0, nil, nil
  while true do
    local ok, err = pcall(function()
      if os.clock() >= nextScan then
        scanUnits()
        nextScan = os.clock() + (invOk and SCAN or SCAN_OFFLINE)
        if seen ~= #order .. ":" .. #freeUnits then seen = #order .. ":" .. #freeUnits terminal() end
      end
      while queue[1] do
        local q = table.remove(queue, 1)
        msg = nil
        act[q[1]](q[2], q[3])
        scanYou()
        if q.from then reply(q.from, msg) end
        os.queueEvent("st_draw")
      end
      local was = invOk
      if scanYou() and st.auto and autoTake() > 0 then scanYou() end
      if invOk and not was then nextScan = math.min(nextScan, os.clock() + SCAN) end
      ready = true
      os.queueEvent("st_draw")
    end)
    if not ok then
      if tostring(err):find("Terminated") then error(err, 0) end
      if err ~= lastErr then lastErr = err print(err) end
      say("Error, see the computer screen")
      nextScan = math.max(nextScan, os.clock() + 5)
    end
    local t = os.startTimer(invOk and 1 or 5) -- a tap doesn't wait for this
    while not queue[1] do
      local e, id = os.pullEvent()
      if e == "timer" and id == t then break end
    end
  end
end

shown = {}
for i = 1, 16 do mon.setPaletteColour(2 ^ (i - 1), PAL[i]) end
local ok, err = pcall(parallel.waitForAny, touches, painter, radio, worker)
for i = 0, 15 do mon.setPaletteColour(2 ^ i, term.nativePaletteColour(2 ^ i)) end
mon.setBackgroundColour(colours.black)
mon.clear()
mon.setCursorPos(1, 1)
mon.write("Storage stopped. Run: storage")
if not ok then printError(err) end
