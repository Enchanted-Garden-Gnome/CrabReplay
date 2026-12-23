--[[
    The stats of one run, island by island, and what was true at any moment of it. Pure logic: collect.lua feeds it
    from the game, timeline.lua shows it.

    Times are seconds since the island was reached, the same as in the island's recording.

    An item is described by a "def": { kind, path, name, rarity }, with kind = the game's pickup type ("Perk",
    "WeaponMod", "Consumable", ...). An item owned is { def, level, total, enh }: total is what the item says it has
    gained so far (the unit depends on the item, see stats.amount), enh its enhancements as text.

    An island starts with what was owned on arrival; from there on every change is noted with its time, and
    inventoryAt() plays the notes back. A change between two islands belongs to the second one.

    The text form has one line per fact, between a version line and an "end" line that shows it is complete.
--]]
local stats = {}

local FIRST, LAST = "crabstats=1", "end=1"
local COUNTERS = { "kills", "dealt", "taken", "crystals", "buys", "rerolls", "salvages", "totems" }
local EQUIP, SLOTS = 3, 4     -- weapon, ability, melee; slots for weapon, ability, melee mods and perks
local PLATE = 100             -- health of an armor plate, and what each level of Tempered adds
local SAME_PICKUP = 1.5       -- seconds between the game's report of a pickup and the inventory showing it
local WORTH_NOTING = 0.01     -- of the max health

local Stats = {}
Stats.__index = Stats

function stats.new() return setmetatable({ islands = {}, defs = {}, byKey = {} }, Stats) end

local function clean(text) return (tostring(text == nil and "" or text):gsub("[|\r\n]", " ")) end

-- One shared table per item, so items can be compared.
function Stats:def(d)
    local key = d.kind .. "|" .. d.path
    if not self.byKey[key] then
        self.defs[#self.defs + 1] = { kind = d.kind, path = d.path, name = clean(d.name), rarity = d.rarity or "", index = #self.defs + 1 }
        self.byKey[key] = self.defs[#self.defs]
    end
    return self.byKey[key]
end

function stats.isTempered(def) return def.path:find("DA_Perk_Tempered", 1, true) ~= nil end

-- ---------------------------------------------------------------- noting

local function island(self) return self.islands[#self.islands] end

local function newIsland(info)
    return { island = info.island, type = info.type, map = info.map, came = info.came, passed = info.passed or {},
        length = 0, earned = 0, spent = 0, own = {}, changes = {}, vitals = {}, counts = {}, equip = {}, slots = {}, picked = {}, left = {}, chests = {} }
end

-- Forgets this island and the ones after it.
function Stats:truncate(number)
    while #self.islands > 0 and island(self).island >= number do table.remove(self.islands) end
    self.now = nil
end

-- info = { island, type, map, came = the portal taken, passed = { the others } }
function Stats:arrive(info)
    if island(self) and island(self).island >= info.island then self:truncate(info.island) end
    self.islands[#self.islands + 1] = newIsland(info)
    self.fresh, self.lastVitals = true, nil
end

function Stats:setMap(map) if island(self) then island(self).map = map end end

local function key(item) return item.def.index end

local function noteInventory(self, is, t, items)
    local before, there = self.now, {}
    for _, item in ipairs(items) do
        local k = key(item)
        there[k] = true
        local old = before[k]
        if not old or old.level ~= item.level or math.abs(old.total - item.total) > 1e-6 or old.enh ~= item.enh then
            is.changes[#is.changes + 1] = { t = t, op = old and "=" or "+", def = item.def, level = item.level, total = item.total, enh = item.enh }
        end
    end
    for _, k in ipairs(self.order) do
        if not there[k] then is.changes[#is.changes + 1] = { t = t, op = "-", def = before[k].def, level = before[k].level, total = before[k].total, enh = "" } end
    end
end

local function differs(a, b, count)
    for i = 1, count do if a[i] ~= b[i] then return true end end
    return false
end

local function noteVitals(self, is, t, s)
    local last = is.vitals[#is.vitals]
    local v = { t = t, health = s.health, max = s.max, plates = s.plates, front = s.front }
    if not last or last.max ~= v.max or last.plates ~= v.plates or last.front ~= v.front
        or math.abs(last.health - v.health) >= WORTH_NOTING * v.max or v.health <= 0 and last.health > 0 then
        is.vitals[#is.vitals + 1] = v
        self.lastVitals = nil
    else
        self.lastVitals = v
    end
end

-- Kills and crystals whenever they change, as the game counts them: over the whole run.
local function noteCounts(is, t, counters)
    local last = is.counts[#is.counts]
    if not last or last.kills ~= counters.kills or last.crystals ~= counters.crystals then
        is.counts[#is.counts + 1] = { t = t, kills = counters.kills, crystals = counters.crystals }
    end
end

-- What the game says at time t: { health, max, plates, front, counters, equip = { weapon, ability, melee },
-- slots = { 4 numbers }, items = { owned, ... } }
function Stats:sample(t, s)
    local is = island(self)
    if not is or s.max <= 0 then return end -- (no crab yet)
    local items, equip = {}, {}
    for i, item in ipairs(s.items) do
        items[i] = { def = self:def(item.def), level = item.level, total = item.total, enh = item.enh }
    end
    for i = 1, EQUIP do equip[i] = s.equip[i] and self:def(s.equip[i]) or false end

    if self.fresh then
        self.fresh = false
        is.first = s.counters
        if self.now then -- (what was owned and counted when the last island was left)
            is.first = self.islands[#self.islands - 1].last
            for i, k in ipairs(self.order) do is.own[i] = self.now[k] end
        else
            self.now, self.order = {}, {}
            for i, item in ipairs(items) do is.own[i], self.now[key(item)], self.order[i] = item, item, key(item) end
        end
    end
    local crystals = s.counters.crystals - (is.last or is.first).crystals
    if crystals > 0 then is.earned = is.earned + crystals else is.spent = is.spent - crystals end
    noteInventory(self, is, t, items)
    self.now, self.order = {}, {}
    for i, item in ipairs(items) do self.now[key(item)], self.order[i] = item, key(item) end

    noteVitals(self, is, t, s)
    noteCounts(is, t, s.counters)
    local e, sl = is.equip[#is.equip], is.slots[#is.slots]
    if not e or differs(e, equip, EQUIP) then equip.t = t is.equip[#is.equip + 1] = equip end
    if not sl or differs(sl, s.slots, SLOTS) then is.slots[#is.slots + 1] = { t = t, table.unpack(s.slots, 1, SLOTS) } end
    is.last, is.length = s.counters, math.max(is.length, t)
end

-- The game reports a pickup.
function Stats:pickup(t, def, level)
    local is = island(self)
    if is then is.picked[#is.picked + 1] = { t = t, def = self:def(def), level = level } end
end

-- An item that was offered and not taken.
function Stats:leftBehind(t, def)
    local is = island(self)
    if is then is.left[#is.left + 1] = { t = t, def = self:def(def) } end
end

function Stats:chest(t, name)
    local is = island(self)
    if is then is.chests[#is.chests + 1] = { t = t, name = clean(name) } end
end

function Stats:leave(length)
    local is = island(self)
    if not is then return end
    if self.lastVitals then is.vitals[#is.vitals + 1] = self.lastVitals self.lastVitals = nil end
    is.length = length
end

-- ---------------------------------------------------------------- asking; i counts the islands kept here from 1

local function lastBefore(notes, t)
    local found
    for _, n in ipairs(notes) do if n.t <= t then found = n else break end end
    return found
end

-- { items = { { def, level, total, enh, new = gained on this island }, ... }, equip = { 3 defs or false }, slots }
function Stats:inventoryAt(i, t)
    local is, items = self.islands[i], {}
    for n, o in ipairs(is.own) do items[n] = { def = o.def, level = o.level, total = o.total, enh = o.enh, new = false } end
    for _, c in ipairs(is.changes) do
        if c.t > t then break end
        local at
        for n, o in ipairs(items) do if o.def == c.def then at = n end end
        if c.op == "-" then
            if at then table.remove(items, at) end
        elseif at then
            items[at].level, items[at].total, items[at].enh = c.level, c.total, c.enh
        else
            items[#items + 1] = { def = c.def, level = c.level, total = c.total, enh = c.enh, new = true }
        end
    end
    return { items = items, equip = lastBefore(is.equip, t) or {}, slots = lastBefore(is.slots, t) or {} }
end

local function armor(v) return v.plates > 0 and v.front + (v.plates - 1) * v.cap or 0 end

-- Health and shields as they changed: { { t, health, max, plates, front, cap, armor }, ... }, with cap = what a new
-- plate holds and armor = the health of all plates.
function Stats:course(i)
    local is, list, caps = self.islands[i], {}, {}
    local cap = PLATE
    for _, o in ipairs(is.own) do if stats.isTempered(o.def) then cap = PLATE * (1 + o.level) end end
    for _, c in ipairs(is.changes) do
        if stats.isTempered(c.def) then caps[#caps + 1] = { t = c.t, cap = c.op == "-" and PLATE or PLATE * (1 + c.level) } end
    end
    local last, n = nil, 1
    local function add(t, v)
        local s = { t = t, health = v.health, max = v.max, plates = v.plates, front = v.front, cap = cap }
        s.armor = armor(s)
        list[#list + 1], last = s, s
    end
    for _, v in ipairs(is.vitals) do
        while caps[n] and caps[n].t < v.t do
            cap = caps[n].cap
            if last then add(caps[n].t, last) end
            n = n + 1
        end
        if caps[n] and caps[n].t == v.t then cap, n = caps[n].cap, n + 1 end
        add(v.t, v)
    end
    for k = n, #caps do cap = caps[k].cap if last then add(caps[k].t, last) end end
    return list
end

-- The same at one moment; nil when unknown.
function Stats:vitalsAt(i, t) return lastBefore(self:course(i), t) end

-- Kills on this island so far and the crystals held, as they changed: { { t, kills, crystals }, ... }. Empty for runs
-- recorded before this was noted.
function Stats:counts(i)
    local is, list = self.islands[i], {}
    for n, c in ipairs(is.counts) do list[n] = { t = c.t, kills = c.kills - is.first.kills, crystals = c.crystals } end
    return list
end

-- The same at one moment; nil when unknown.
function Stats:countsAt(i, t) return lastBefore(self:counts(i), t) end

-- The crystals held at the end of this island.
function Stats:crystals(i)
    local last = self.islands[i].last
    return last and last.crystals or 0
end

-- What was picked up and what was lost, in order: { { t, def, level, lost }, ... }
function Stats:picks(i)
    local is, list, open = self.islands[i], {}, {}
    for n, p in ipairs(is.picked) do list[n] = { t = p.t, def = p.def, level = p.level, order = n } open[n] = list[n] end
    local function reported(def, t, level)
        for n, p in pairs(open) do
            if p.def == def and math.abs(p.t - t) <= SAME_PICKUP then
                open[n] = nil
                p.level = level or p.level
                return true
            end
        end
    end
    local function add(p) p.order = #list + 1 list[#list + 1] = p end
    local levels = {}
    for _, o in ipairs(is.own) do levels[o.def] = o.level end
    for _, c in ipairs(is.changes) do
        if c.op == "-" then
            levels[c.def] = nil
            add{ t = c.t, def = c.def, lost = true }
        else
            if c.level > (levels[c.def] or 0) and not reported(c.def, c.t, c.level) then add{ t = c.t, def = c.def, level = c.level } end
            levels[c.def] = c.level
        end
    end
    for n = 2, #is.equip do
        for k = 1, EQUIP do
            local def = is.equip[n][k]
            if def and def ~= is.equip[n - 1][k] and not reported(def, is.equip[n].t) then add{ t = is.equip[n].t, def = def, level = 1 } end
        end
    end
    table.sort(list, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.order < b.order end)
    return list
end

-- The items whose own total grew: { { def, gain, total }, ... }
function Stats:growth(i)
    local is, list, by = self.islands[i], {}, {}
    local before = {}
    for _, o in ipairs(is.own) do before[o.def] = o.total end
    for _, c in ipairs(is.changes) do
        if c.op == "=" and before[c.def] and c.total ~= before[c.def] then
            local g = by[c.def]
            if not g then g = { def = c.def, gain = 0 } by[c.def] = g list[#list + 1] = g end
            g.gain, g.total = g.gain + c.total - before[c.def], c.total
        end
        before[c.def] = c.op ~= "-" and c.total or nil
    end
    local grown = {} -- (some totals can fall, too)
    for _, g in ipairs(list) do if g.gain > 0 then grown[#grown + 1] = g end end
    return grown
end

-- What was counted on this island: kills, dealt, taken, earned, spent, buys, rerolls, salvages, totems.
function Stats:counters(i)
    local is, out = self.islands[i], {}
    for _, name in ipairs(COUNTERS) do out[name] = is.first and is.last[name] - is.first[name] or 0 end
    out.earned, out.spent = is.earned, is.spent
    return out
end

function Stats:soFar(i, name)
    local sum = 0
    for n = 1, i do sum = sum + self:counters(n)[name] end
    return sum
end

-- ---------------------------------------------------------------- what the items' totals mean

local UNITS = { -- the name of the item's asset without its type -> { unit, factor }
    Fortitude = { "max health" }, Bullseye = { "max health" }, PersonalSpace = { "max health" }, ValuedCustomer = { "max health" },
    LiquidCore = { "max health" }, DamageSeeker = { "max health" },
    Endurance = { "health healed" }, Regenerator = { "health healed" }, Scavenger = { "health healed" }, GrimReaper = { "health healed" },
    HealthShot = { "health healed" }, RingOfParrying = { "health healed" },
    Paycheck = { "crystals" }, GoldCoating = { "crystals" }, MoneyShot = { "crystals" }, SlipperySlope = { "crystals" }, RingOfDividends = { "crystals" },
    GiantSlayer = { "% damage", 100 }, TastyOrange = { "% damage", 100 }, Assassin = { "% damage", 100 }, Checklist = { "% damage", 100 },
    Gemstone = { "% damage", 100 }, SilverLining = { "% damage", 100 },
    TurboRing = { "% fire rate", 100 }, RingOfVigor = { "% max health" }, RingOfWisdom = { "% critical chance" },
    BountyHunter = { "drops" }, Driller = { "drops" }, RareTreasure = { "drops" },
    BonusChests = { "extra chests" }, CarePackage = { "extra chests" }, DoubleVision = { "extra chests" }, DuplicationRing = { "extra chests" },
    PerformanceBonus = { "extra chests" },
    StreamerLoot = { "upgrades" }, LuckyLock = { "upgrades" }, BarterRing = { "free purchases" },
}

-- 12345.4 -> "12,345"; below 10 with one decimal where there is one
function stats.number(x)
    if math.abs(x) >= 1e6 then return (string.format("%.1fM", x / 1e6):gsub("%.0M", "M")) end
    if math.abs(x) < 10 then return (string.format("%.1f", x):gsub("%.0$", "")) end
    local text, n = string.format("%.0f", x), 1
    while n > 0 do text, n = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2") end
    return text
end

-- An item's total, or a part of it, with its unit.
function stats.amount(def, x)
    local unit = UNITS[def.path:match("_([^_]+)$") or ""]
    if not unit then return stats.number(x) end
    local text = stats.number(x * (unit[2] or 1))
    return text .. (unit[1]:sub(1, 1) == "%" and "" or " ") .. unit[1]
end

-- ---------------------------------------------------------------- text

local function num(x)
    if math.type(x) == "integer" then return tostring(x) end
    return (string.format("%.4f", x):gsub("0+$", ""):gsub("%.$", ""))
end

local function islandText(is)
    local out = {}
    local function line(kind, ...)
        local f = table.pack(...)
        for i = 1, f.n do f[i] = type(f[i]) == "number" and num(f[i]) or clean(f[i]) end
        out[#out + 1] = kind .. "=" .. table.concat(f, "|", 1, f.n)
    end
    local function equip(e) return e[1] and e[1].index or 0, e[2] and e[2].index or 0, e[3] and e[3].index or 0 end
    line("island", is.island, is.type, is.map, is.length, is.earned, is.spent)
    if is.came then line("came", is.came) end
    for _, p in ipairs(is.passed) do line("passed", p) end
    if is.first then
        local a, b = {}, {}
        for n, name in ipairs(COUNTERS) do a[n], b[n] = is.first[name], is.last[name] end
        line("first", table.unpack(a)) line("last", table.unpack(b))
    end
    for _, o in ipairs(is.own) do line("own", o.def.index, o.level, o.total, o.enh) end
    for _, c in ipairs(is.changes) do line("inv", c.t, c.op, c.def.index, c.level, c.total, c.enh) end
    for _, v in ipairs(is.vitals) do line("vit", v.t, v.health, v.max, v.plates, v.front) end
    for _, c in ipairs(is.counts) do line("cnt", c.t, c.kills, c.crystals) end
    for _, e in ipairs(is.equip) do line("equip", e.t, equip(e)) end
    for _, s in ipairs(is.slots) do line("slots", s.t, table.unpack(s, 1, SLOTS)) end
    for _, p in ipairs(is.picked) do line("pick", p.t, p.def.index, p.level) end
    for _, p in ipairs(is.left) do line("left", p.t, p.def.index) end
    for _, c in ipairs(is.chests) do line("chest", c.t, c.name) end
    return table.concat(out, "\n")
end

function Stats:text()
    local out = { FIRST }
    for _, d in ipairs(self.defs) do out[#out + 1] = string.format("def=%s|%s|%s|%s", d.kind, d.path, d.name, d.rarity) end
    for i, is in ipairs(self.islands) do
        -- (an island that was left does not change any more)
        if i < #self.islands then is.text = is.text or islandText(is) end
        out[#out + 1] = i < #self.islands and is.text or islandText(is)
    end
    out[#out + 1] = LAST
    return table.concat(out, "\n") .. "\n"
end

local function read(text)
    local lines = {}
    for l in text:gmatch("[^\r\n]+") do lines[#lines + 1] = l end
    assert(lines[1] == FIRST and lines[#lines] == LAST)
    local s, is, from = stats.new(), nil, nil
    -- (these islands do not change any more: their text is kept for writing it again)
    local function done(n) if is then is.text = table.concat(lines, "\n", from, n) end end
    for n = 2, #lines - 1 do
        local kind, rest = lines[n]:match("^(%w+)=(.*)$")
        local f = {}
        for field in (rest .. "|"):gmatch("([^|]*)|") do f[#f + 1] = field end
        local function number(i) return assert(math.tointeger(tonumber(f[i])) or tonumber(f[i])) end
        local function def(i) return assert(s.defs[number(i)]) end
        local function numbers(from, count) local t = {} for i = 1, count do t[i] = number(from + i - 1) end return t end
        local function add(list, value) list[#list + 1] = value end
        if kind == "def" then
            s:def{ kind = f[1], path = f[2], name = f[3], rarity = f[4] }
        elseif kind == "island" then
            done(n - 1)
            from = n
            is = newIsland{ island = number(1), type = f[2], map = f[3] ~= "" and f[3] or nil }
            is.length, is.earned, is.spent = number(4), number(5), number(6)
            add(s.islands, is)
        elseif kind == "came" then is.came = f[1]
        elseif kind == "passed" then add(is.passed, f[1])
        elseif kind == "first" or kind == "last" then
            is[kind] = {}
            for i, name in ipairs(COUNTERS) do is[kind][name] = number(i) end
        elseif kind == "own" then add(is.own, { def = def(1), level = number(2), total = number(3), enh = f[4] })
        elseif kind == "inv" then add(is.changes, { t = number(1), op = f[2], def = def(3), level = number(4), total = number(5), enh = f[6] })
        elseif kind == "vit" then add(is.vitals, { t = number(1), health = number(2), max = number(3), plates = number(4), front = number(5) })
        elseif kind == "cnt" then add(is.counts, { t = number(1), kills = number(2), crystals = number(3) })
        elseif kind == "equip" then
            local e = { t = number(1) }
            for i = 1, EQUIP do e[i] = number(i + 1) > 0 and def(i + 1) end
            add(is.equip, e)
        elseif kind == "slots" then
            local e = numbers(2, SLOTS)
            e.t = number(1)
            add(is.slots, e)
        elseif kind == "pick" then add(is.picked, { t = number(1), def = def(2), level = number(3) })
        elseif kind == "left" then add(is.left, { t = number(1), def = def(2) })
        elseif kind == "chest" then add(is.chests, { t = number(1), name = f[2] })
        end
    end
    done(#lines - 1)
    return s
end

-- The stats in this text; nil if there are none or it is damaged.
function stats.parse(text)
    local ok, s = pcall(read, text or "")
    return ok and s or nil
end

return stats
