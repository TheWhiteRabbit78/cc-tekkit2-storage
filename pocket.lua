-- storage remote for an advanced pocket computer
-- Left-click = take, right-click = store, type = search, wheel/arrows = scroll. Ctrl+T stops.
local PROTO = "cc-storage"
if not term.isColour() then error("This needs an ADVANCED pocket computer", 0) end
local modem = false
for _, s in ipairs({ "back", "left", "right", "top", "bottom", "front" }) do
  if peripheral.getType(s) == "modem" and peripheral.call(s, "isWireless") then rednet.open(s) modem = true end
end
if not modem then error("This pocket computer has no wireless or ender modem", 0) end

local BG, WHITE, GREEN, BLUE, GRAY, DIM, RED = "f", "0", "5", "b", "7", "8", "e"
local W, H = term.getSize()
local base, rev, lastSeen, lastAsk, lastInput = nil, nil, nil, -99, os.clock()
local list, auto, free, reach = {}, nil, 0, true
local search, mod, amount, top, menu = "", "All", 64, 1, false
local note, noteUntil = "Looking for the base...", math.huge
local hot = {}

local function say(t, secs) note, noteUntil = t, os.clock() + (secs or 6) end
local function send(m)
  if base then rednet.send(base, m, PROTO) else rednet.broadcast(m, PROTO) end
end
local function ask()
  lastAsk = os.clock()
  if lastSeen and os.clock() - lastSeen > 15 then base = nil end -- base restarted or replaced: look again
  send({ t = "get", rev = rev })
end

-- ---------- text helpers ----------
local function short(n)
  if n >= 1e9 then return ("%.1fB"):format(n / 1e9) end
  if n >= 1e6 then return ("%.1fM"):format(n / 1e6) end
  if n >= 1e5 then return ("%dk"):format(math.floor(n / 1e3)) end
  return (tostring(n):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse())
end
local CUTS = { { "Logistics Pipe", "Pipe" }, { "Logistics ", "" }, { "Upgrade", "Upg" }, { "Module", "Mod" },
  { "Generator", "Gen" }, { "Extraction", "Extr" }, { "Overclocker", "Overcl" }, { "Compressor", "Compr" },
  { "Electrolyzer", "Electrol" }, { "Extractor", "Extr" }, { "Broadcaster", "Broadc" }, { "Stock Keeper", "Stock Kpr" } }
local function fit(tag, name, w)
  local lead = #tag > 0 and #tag + 1 or 0
  for _, c in ipairs(CUTS) do
    if lead + #name <= w then break end
    name = name:gsub(c[1], c[2])
    tag = tag:gsub(c[1], c[2])
    lead = #tag > 0 and #tag + 1 or 0
  end
  if lead + #name > w then name = name:sub(1, math.max(0, w - lead - 1)) .. "." end
  return tag, name
end

-- ---------- drawing ----------
local rows
local function put(x, y, s, fg, bg)
  local r = rows[y]
  for i = 1, #s do
    local c = x + i - 1
    if r and c >= 1 and c <= W then r.t[c], r.f[c] = s:sub(i, i), fg or WHITE if bg then r.b[c] = bg end end
  end
end
local function zone(x, y, w, fn) hot[#hot + 1] = { x, y, x + w - 1, fn } end
local function button(x, y, s, bg, fn)
  s = " " .. s .. " "
  put(x, y, s, bg == GREEN and BG or WHITE, bg or GRAY)
  zone(x, y, #s, fn)
  return x + #s + 1
end

local function filtered()
  local l, words = {}, {}
  for w in search:lower():gmatch("%S+") do words[#words + 1] = w end
  for _, t in ipairs(list) do
    local ok = mod == "All" or t.mod == mod
    for _, w in ipairs(words) do ok = ok and t.find:find(w, 1, true) end
    if ok then l[#l + 1] = t end
  end
  return l
end
local function linked() return lastSeen and os.clock() - lastSeen < 25 end
local function act(m, wait)
  lastInput = os.clock()
  if not linked() then return say("No answer from the base") end
  send(m)
  say(wait)
end

local FIRST, LAST = 4, H - 2
local function draw()
  rows, hot = {}, {}
  for y = 1, H do
    rows[y] = { t = {}, f = {}, b = {} }
    for x = 1, W do rows[y].t[x], rows[y].f[x], rows[y].b[x] = " ", WHITE, BG end
  end
  put(1, 1, (" "):rep(W), WHITE, BLUE)
  put(2, 1, "STORAGE", WHITE, BLUE)
  if auto ~= nil then
    local s = auto and "Auto: ON" or "Auto: OFF"
    button(W - #s - 1, 1, s, auto and GREEN or GRAY, function() act({ t = "auto", a = not auto }, "Switching auto-take...") end)
  end
  put(1, 2, ">", DIM)
  if search == "" then put(3, 2, "type to search", DIM)
  else
    put(3, 2, search:sub(-(W - 6)) .. "_")
    button(W - 2, 2, "x", nil, function() search, top = "", 1 end)
  end
  button(1, 3, (mod == "All" and "All mods" or mod):sub(1, 11) .. (menu and " ^" or " v"), menu and BLUE or GRAY, function() menu = not menu end)
  local x = W - 10
  for _, n in ipairs({ 1, 16, 64 }) do
    local s = (n == 1 and " " or "") .. n
    if n == 1 then s = "1" end
    x = button(x, 3, s, amount == n and BLUE or GRAY, function() amount = n end) - 1
  end

  if menu then
    local count, mods = {}, {}
    for _, t in ipairs(list) do
      if not count[t.mod] then mods[#mods + 1] = t.mod end
      count[t.mod] = (count[t.mod] or 0) + 1
    end
    table.sort(mods, function(a, b) if count[a] ~= count[b] then return count[a] > count[b] end return a < b end)
    table.insert(mods, 1, "All")
    count.All = #list
    for i, m in ipairs(mods) do
      local y = FIRST + i - 1
      if y <= LAST then
        put(1, y, (" "):rep(W), WHITE, m == mod and BLUE or BG)
        put(2, y, m, WHITE)
        put(W - #tostring(count[m]), y, tostring(count[m]), GREEN)
        zone(1, y, W, function() mod, menu, top = m, false, 1 end)
      end
    end
  else
    local l = filtered()
    local n = LAST - FIRST + 1
    top = math.max(1, math.min(top, #l - n + 1))
    for i = 0, n - 1 do
      local t = l[top + i]
      if t then
        local y = FIRST + i
        local right = short(t.stored)
        put(W - #right + 1, y, right, GREEN)
        local edge = W - math.max(#right, 5) - 1
        if t.you > 0 then
          local s = "+" .. short(t.you)
          put(edge - #s + 1, y, s, WHITE, GRAY)
          edge = edge - #s - 1
        end
        local tag, name = fit(t.tag, t.name, edge)
        if #tag > 0 then put(1, y, tag, WHITE, BLUE) end
        put(#tag > 0 and #tag + 2 or 1, y, name)
        zone(1, y, W, function(b)
          if b == 2 then
            if t.you > 0 then act({ t = "store", a = t.key }, "Storing...") else say("You're not carrying any") end
          elseif b == 1 then act({ t = "take", a = t.key, n = amount }, "Taking...") end
        end)
      end
    end
    if #list > 0 and #l == 0 then put(2, FIRST + 1, "Nothing found", DIM) end
    rows.info = #l > n and (top .. "-" .. math.min(#l, top + n - 1) .. "/" .. #l) or (#l .. " items")
  end

  local line, col = "", DIM
  if os.clock() < noteUntil then line, col = note, WHITE
  elseif not linked() then line, col = "No answer from the base", RED
  elseif not reach then line, col = "Base can't reach you", RED
  else line = (rows.info or "") .. ", " .. free .. " free units" end
  put(1, H - 1, line:sub(1, W), col)
  button(1, H, "Store all", nil, function() act({ t = "storeAll" }, "Storing everything...") end)
  button(W - 10, H, "Learn new", nil, function() act({ t = "learn" }, "Learning...") end)
  for y = 1, H do
    term.setCursorPos(1, y)
    term.blit(table.concat(rows[y].t), table.concat(rows[y].f), table.concat(rows[y].b))
  end
end

local function receive(id, m)
  base, lastSeen = id, os.clock()
  if auto == nil or note:find("^Looking") or note:find("^No answer") then noteUntil = 0 end
  auto, free, reach = m.auto, m.free or 0, m.reach
  if m.list then
    rev, list = m.rev, {}
    for line in m.list:gmatch("[^\n]+") do
      local k, tag, name, md, stored, you = line:match("^(.-)\t(.-)\t(.-)\t(.-)\t(%-?[%d%.e%+]+)\t(%-?[%d%.e%+]+)$")
      if k then
        list[#list + 1] = { key = k, tag = tag, name = name, mod = md, stored = tonumber(stored), you = tonumber(you),
          find = (tag .. " " .. name .. " " .. md):lower() }
      end
    end
  end
  if m.note then say(m.note) end
end

local function main()
  ask()
  local tick = os.startTimer(1)
  while true do
    draw()
    local e, a, b, c = os.pullEvent()
    if e == "timer" and a == tick then
      tick = os.startTimer(1)
      -- ask often while you're using it, rarely when it just sits in your inventory
      local every = (not linked() or os.clock() - lastInput < 60) and 2 or 15
      if os.clock() - lastAsk >= every then ask() end
    elseif e == "rednet_message" and c == PROTO and type(b) == "table" and b.t == "state" then receive(a, b)
    elseif e == "mouse_click" then
      lastInput = os.clock()
      for i = #hot, 1, -1 do
        local z = hot[i]
        if c == z[2] and b >= z[1] and b <= z[3] then z[4](a) break end
      end
    elseif e == "mouse_scroll" then lastInput = os.clock() top = top + a * 3
    elseif e == "char" then lastInput = os.clock() search, top, menu = search .. a, 1, false
    elseif e == "paste" then lastInput = os.clock() search, top, menu = search .. a, 1, false
    elseif e == "key" then
      lastInput = os.clock()
      if a == keys.backspace then search, top = search:sub(1, -2), 1
      elseif a == keys.delete then search, top = "", 1
      elseif a == keys.down then top = top + 1
      elseif a == keys.up then top = top - 1
      elseif a == keys.pageDown then top = top + (LAST - FIRST)
      elseif a == keys.pageUp then top = top - (LAST - FIRST) end
    end
  end
end

term.setPaletteColour(2 ^ 15, 0x202024)
term.setPaletteColour(2 ^ 11, 0x1c54cd)
term.setPaletteColour(2 ^ 5, 0x7fcc19)
local ok, err = pcall(main)
for i = 0, 15 do term.setPaletteColour(2 ^ i, term.nativePaletteColour(2 ^ i)) end
term.setBackgroundColour(colours.black)
term.setTextColour(colours.white)
term.clear()
term.setCursorPos(1, 1)
if ok or tostring(err):find("Terminated") then print("Stopped. Run: storage") else printError(err) end
