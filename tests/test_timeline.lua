-- The arithmetic of the run timeline: columns, moments, and the steps of health and shields.
package.preload.game = function() return {} end
package.preload.log = function() return { info = function() end, guarded = function(_, f) return f end } end
local T, stats = require("timeline"), require("stats")
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end
local function near(got, want) if math.abs(got - want) > 0.01 then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end

local RIFLE = { kind = "Weapon", path = "/Game/DA_Weapon_Rifle", name = "Rifle" }
local function sample(health, max, plates, front, level)
    return { health = health, max = max, plates = plates or 0, front = front or 0, equip = { RIFLE }, slots = { 8, 8, 8, 8 },
        counters = { kills = 0, dealt = 0, taken = 0, crystals = 0, buys = 0, rerolls = 0, salvages = 0, totems = 0 },
        items = level and { { def = { kind = "Perk", path = "/Game/DA_Perk_Tempered", name = "Tempered" }, level = level, total = 0, enh = "" } } or {} }
end
local function run(lengths)
    local s = stats.new()
    for i, l in ipairs(lengths) do s:arrive{ island = i, type = "Arena" } s:sample(0, sample(100, 100)) s:leave(l) end
    return s
end

local cols = T.columns(run{ 60, 0, 600 })
eq(#cols, 3) eq(cols[1].x, 0) eq(cols[2].x, cols[1].w) eq(cols[3].x, cols[1].w + cols[2].w)
assert(cols[1].w > cols[2].w and cols[3].w > cols[1].w and cols[3].w <= 520, "longer islands are wider, within reason")

-- moments: from a place to a time and back, also outside of the run
local i, t = T.momentAt(cols, cols[1].w / 2) eq(i, 1) near(t, 30)
i, t = T.momentAt(cols, cols[3].x) eq(i, 3) near(t, 0)
i, t = T.momentAt(cols, -50) eq(i, 1) near(t, 0)
i, t = T.momentAt(cols, 1e6) eq(i, 3) near(t, 600)
near(T.placeOf(cols, 1, 30), cols[1].w / 2) near(T.placeOf(cols, 3, 600), cols[3].x + cols[3].w)
i, t = T.momentAt(cols, cols[2].x + 5) eq(i, 2) near(t, 0) -- (an island of no length)

-- the moment of saving, by the island's number; a run can lack that island
local kept = run{ 60, 30 }
i, t = T.savedIn(kept, { island = 2, at = 12 }) eq(i, 2) eq(t, 12)
i, t = T.savedIn(kept, { island = 2, at = 99 }) eq(t, 30)
eq(T.savedIn(kept, { island = 7, at = 1 }), nil) eq(T.savedIn(kept, nil), nil)

-- scrolling stops at the ends; a run that fits does not scroll
eq(T.scroll(5000, 2000, 1500), 500) eq(T.scroll(-20, 2000, 1500), 0) eq(T.scroll(300, 1000, 1500), 0)

-- steps: one per change, dips are never lost, equal neighbours are one step
local s = stats.new() s:arrive{ island = 1, type = "Arena" }
s:sample(0, sample(100, 100)) s:sample(5, sample(20, 100)) s:sample(5.1, sample(100, 100)) s:sample(8, sample(100, 100, 2, 60, 1)) s:leave(10)
local steps = T.steps(s:course(1), 10, 100, 4)
eq(#steps, 4)
eq(steps[1].health, 100) eq(steps[2].health, 20) eq(steps[3].health, 100) eq(steps[4].plates, 2) eq(steps[4].cap, 200) eq(steps[4].front, 60)
near(steps[1].x, 0) near(steps[4].x + steps[4].w, 100)
for n = 2, 4 do near(steps[n].x, steps[n - 1].x + steps[n - 1].w) end
eq(#T.steps({}, 10, 100, 4), 0)

-- a line: one piece per value, each with what was true at its end, so the last one is the island's result
local notes = { { t = 0, kills = 0 }, { t = 5, kills = 3 }, { t = 5.1, kills = 4 }, { t = 9.9, kills = 7 } }
local line = T.line(notes, "kills", 10, 100, 4)
eq(#line, 3) eq(line[1].value, 0) eq(line[2].value, 4) eq(line[3].value, 7)
near(line[1].x, 0) near(line[2].x, line[1].w) near(line[3].x + line[3].w, 100)
line = T.line(notes, "kills", 0, 100, 4) eq(#line, 1) eq(line[1].value, 7) eq(line[1].w, 100) -- (an island of no length)
eq(#T.line({}, "kills", 10, 100, 4), 0)

-- lists that do not fit say how many more there are
local shown, more = T.fitting({ 1, 2, 3, 4, 5 }, 5) eq(#shown, 5) eq(more, 0)
shown, more = T.fitting({ 1, 2, 3, 4, 5, 6, 7 }, 5) eq(#shown, 4) eq(more, 3)

-- chips flow into rows
local places, rows = T.flow({ 100, 100, 100 }, 250, 10) eq(rows, 2) eq(places[2].x, 110) eq(places[3].x, 0) eq(places[3].row, 2)

eq(T.short("Regeneration Chest", 1000, 14), "Regeneration Chest")
assert(#T.short("Regeneration Chest", 60, 14) < 10, "cut to fit")
