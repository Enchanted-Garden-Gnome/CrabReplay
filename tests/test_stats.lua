-- The stats of a run: what is noted, and what was true at a moment.
local stats = require("stats")
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end
local function near(got, want) if math.abs(got - want) > 0.01 then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end

local function def(kind, id, name, rarity) return { kind = kind, path = "/Game/X/DA_" .. kind .. "_" .. id, name = name or id, rarity = rarity or "Common" } end
local FORT, TEMPERED, TURBO, RIFLE = def("Perk", "Fortitude"), def("Perk", "Tempered"), def("Relic", "TurboRing", "Turbo Ring"), def("Weapon", "Rifle")
local ARMOR = def("Consumable", "Armor")
local function item(d, level, total, enh) return { def = d, level = level or 1, total = total or 0, enh = enh or "" } end
-- s = { kills, health, max, plates, front, items, ... }
local function sample(s)
    local counters = { kills = 0, dealt = 0, taken = 0, crystals = 0, buys = 0, rerolls = 0, salvages = 0, totems = 0 }
    for k, v in pairs(s.counters or {}) do counters[k] = v end
    return { health = s.health or 100, max = s.max or 100, plates = s.plates or 0, front = s.front or 0,
        counters = counters, equip = { s.weapon or RIFLE }, slots = { 8, 8, 8, 8 }, items = s.items or {} }
end
local function names(list) local t = {} for i, x in ipairs(list) do t[i] = (x.lost and "-" or "") .. x.def.name .. (x.level or "") end return table.concat(t, " ") end
local function run() local s = stats.new() s:arrive{ island = 1, type = "Arena", map = "Tropical_Arena_A" } return s end

local tests = {}

function tests.inventory_at_a_moment()
    local s = run()
    s:sample(0, sample{ items = { item(FORT) } })
    s:sample(5, sample{ items = { item(FORT), item(TURBO) } })
    s:sample(9, sample{ items = { item(FORT, 2, 40), item(TURBO) } })
    s:sample(12, sample{ items = { item(FORT, 2, 40) } })
    s:leave(20)
    eq(names(s:inventoryAt(1, 0).items), "Fortitude1")
    eq(names(s:inventoryAt(1, 5).items), "Fortitude1 Turbo Ring1")
    eq(names(s:inventoryAt(1, 10).items), "Fortitude2 Turbo Ring1")
    eq(s:inventoryAt(1, 10).items[1].total, 40)
    eq(s:inventoryAt(1, 8).items[1].total, 0)
    eq(names(s:inventoryAt(1, 20).items), "Fortitude2")
    eq(s:inventoryAt(1, 5).items[1].new, false) eq(s:inventoryAt(1, 5).items[2].new, true)
    eq(s:inventoryAt(1, 5).equip[1].name, "Rifle") eq(s:inventoryAt(1, 5).slots[1], 8)
end

function tests.the_same_name_in_two_kinds_is_two_items()
    local s = run()
    local a, b = def("WeaponMod", "Homing"), def("AbilityMod", "Homing")
    s:sample(0, sample{ items = { item(a, 1), item(b, 3) } })
    eq(names(s:inventoryAt(1, 1).items), "Homing1 Homing3")
end

function tests.a_weapon_change_is_seen()
    local s = run()
    s:sample(0, sample{}) s:sample(4, sample{ weapon = def("Weapon", "Bow") })
    eq(s:inventoryAt(1, 3).equip[1].name, "Rifle") eq(s:inventoryAt(1, 4).equip[1].name, "Bow")
end

function tests.what_changes_between_islands_belongs_to_the_next()
    local s = run()
    s:sample(0, sample{ items = { item(FORT) } }) s:leave(10)
    s:arrive{ island = 2, type = "Arena" }
    s:sample(0.5, sample{ items = { item(FORT, 1, 7), item(TURBO) } }) s:leave(10)
    eq(names(s:picks(2)), "Turbo Ring1")
    eq(s:growth(2)[1].gain, 7)
    eq(s:inventoryAt(2, 1).items[2].new, true)
end

function tests.armor_health_counts_the_plates_behind()
    local s = run()
    s:sample(0, sample{ plates = 2, front = 38 })
    s:sample(5, sample{ plates = 3, front = 38, items = { item(TEMPERED, 2) } })
    s:sample(8, sample{ health = 60, items = { item(TEMPERED, 2) } })
    eq(s:vitalsAt(1, 1).armor, 138)
    eq(s:vitalsAt(1, 6).cap, 300) eq(s:vitalsAt(1, 6).armor, 638)
    eq(s:vitalsAt(1, 9).armor, 0) eq(s:vitalsAt(1, 9).health, 60)
end

function tests.vitals_are_noted_when_they_change()
    local s = run()
    for t = 0, 400 do s:sample(t / 4, sample{ health = t < 200 and 100 or 100 - (t - 200) / 50 }) end
    s:leave(100)
    assert(#s.islands[1].vitals <= 8, #s.islands[1].vitals .. " notes")
    near(s:vitalsAt(1, 100).health, 96)
end

function tests.a_moment_before_the_first_sample()
    local s = run()
    eq(s:vitalsAt(1, 0), nil) eq(#s:inventoryAt(1, 0).items, 0) eq(#s:picks(1), 0) eq(s:counters(1).kills, 0)
end

function tests.a_sample_without_a_crab_is_ignored()
    local s = run()
    s:sample(0, sample{ health = 0, max = 0 }) s:sample(1, sample{})
    eq(s:vitalsAt(1, 1).health, 100)
end

function tests.counters_per_island_and_so_far()
    local s = run()
    s:sample(0, sample{ counters = { kills = 0, crystals = 100 } })
    s:sample(5, sample{ counters = { kills = 10, crystals = 250 } })
    s:sample(6, sample{ counters = { kills = 17, crystals = 50, buys = 1 } }) s:leave(10)
    s:arrive{ island = 2, type = "Arena" }
    s:sample(0, sample{ counters = { kills = 17, crystals = 50, buys = 1 } }) s:sample(3, sample{ counters = { kills = 46, crystals = 50, buys = 1 } })
    eq(s:counters(1).kills, 17) eq(s:counters(2).kills, 29) eq(s:soFar(2, "kills"), 46)
    eq(s:counters(1).earned, 150) eq(s:counters(1).spent, 200) eq(s:counters(1).buys, 1) eq(s:counters(2).buys, 0)
end

function tests.picks_join_what_the_game_reports_and_what_the_inventory_shows()
    local s = run()
    s:sample(0, sample{})
    s:pickup(3, TURBO, 1) s:sample(3.2, sample{ items = { item(TURBO) } })
    s:pickup(5, ARMOR, 1) -- never in the inventory
    s:sample(7, sample{ items = { item(TURBO), item(FORT) } }) -- (not reported)
    s:sample(8, sample{ items = { item(TURBO, 2) } }) -- a level up, and one lost
    eq(names(s:picks(1)), "Turbo Ring1 Armor1 Fortitude1 Turbo Ring2 -Fortitude")
end

function tests.growth_never_goes_below_zero_and_starts_anew_after_a_loss()
    local s = run()
    s:sample(0, sample{ items = { item(FORT, 1, 80) } })
    s:sample(1, sample{ items = { item(FORT, 1, 120) } })
    s:sample(2, sample{}) s:sample(3, sample{ items = { item(FORT) } }) s:sample(4, sample{ items = { item(FORT, 1, 40) } })
    local g = s:growth(1)
    eq(#g, 1) eq(g[1].gain, 80) eq(g[1].total, 40)
end

function tests.amounts_have_their_unit()
    eq(stats.amount(FORT, 40), "40 max health") eq(stats.amount(TURBO, 0.03), "3% fire rate")
    eq(stats.amount(def("Perk", "SomethingNew"), 12), "12") eq(stats.amount(def("Perk", "SomethingNew"), 0.5), "0.5")
    eq(stats.amount(def("Perk", "Paycheck"), 12345.4), "12,345 crystals")
end

function tests.portals_and_chests()
    local s = run()
    s:sample(0, sample{}) s:chest(2, "Damage Chest") s:leftBehind(3, FORT) s:leave(5)
    s:arrive{ island = 2, type = "Shop", came = "Shop", passed = { "Arena, Speed", "Arena, Economy" } }
    eq(s.islands[1].came, nil) eq(s.islands[2].came, "Shop") eq(s.islands[2].passed[2], "Arena, Economy")
    eq(s.islands[1].chests[1].name, "Damage Chest") eq(s.islands[1].left[1].def.name, "Fortitude")
end

local function full()
    local s = run()
    s:sample(0, sample{ items = { item(FORT, 1, 0, "Bouncing,Sticky") }, plates = 1, front = 55.5 })
    s:pickup(2, ARMOR, 1) s:chest(1, "A|b") s:leftBehind(2, TURBO)
    s:sample(4, sample{ counters = { kills = 9, crystals = 3000000000 }, items = { item(FORT, 1, 0.03, "Bouncing"), item(TURBO) }, health = 50.25, weapon = def("Weapon", "Bow") })
    s:sample(5, sample{ counters = { kills = 9 }, items = { item(TURBO) } })
    s:leave(6.5)
    s:arrive{ island = 2, type = "Elite", map = "Arctic_Elite_A", came = "Elite, Greed", passed = { "Arena" } }
    s:sample(0, sample{ items = { item(TURBO, 1, 0.03) } }) s:leave(3)
    return s
end

function tests.text_and_back()
    local s = full()
    local text = s:text()
    local r = stats.parse(text)
    eq(r:text(), text)
    eq(#r.islands, 2) eq(r.islands[1].length, 6.5) eq(r.islands[2].came, "Elite, Greed") eq(r.islands[2].passed[1], "Arena")
    eq(names(r:inventoryAt(1, 4.5).items), names(s:inventoryAt(1, 4.5).items))
    eq(r:inventoryAt(1, 0).items[1].enh, "Bouncing,Sticky") eq(r:inventoryAt(1, 4.5).items[1].enh, "Bouncing")
    eq(r:inventoryAt(1, 4.5).equip[1].name, "Bow") eq(names(r:picks(1)), names(s:picks(1)))
    near(r:vitalsAt(1, 4).health, 50.25) eq(r:counters(1).kills, 9) eq(r:counters(1).earned, 3000000000)
    eq(r:growth(2)[1].gain, 0.03) eq(r.islands[1].chests[1].name, "A b") eq(r.islands[1].left[1].def.name, "Turbo Ring")
end

function tests.a_damaged_text_gives_nothing()
    local text = full():text()
    eq(stats.parse(nil), nil) eq(stats.parse(""), nil) eq(stats.parse(text:sub(1, #text // 2)), nil)
    eq(stats.parse((text:gsub("\nown=%d+", "\nown=999", 1))), nil) eq(stats.parse((text:gsub("\nvit=[%d.]+", "\nvit=x", 1))), nil)
end

function tests.an_island_still_being_played_is_in_the_text()
    local s = run()
    s:sample(0, sample{}) s:sample(7, sample{ counters = { kills = 3 } })
    local r = stats.parse(s:text())
    eq(r:counters(1).kills, 3) eq(r.islands[1].length, 7)
end

function tests.continuing_replaces_islands_played_again()
    local r = stats.parse(full():text())
    r:truncate(2) eq(#r.islands, 1)
    r:arrive{ island = 2, type = "Shop" } r:sample(0, sample{ items = { item(FORT, 1, 5) } })
    eq(#r.islands, 2) eq(#r:picks(2), 0) eq(#r:growth(2), 0) -- (the game put the run back: nothing was gained here)
end

function tests.kills_and_crystals_over_time()
    local s = run()
    s:sample(0, sample{ counters = { crystals = 100 } })
    s:sample(2, sample{ counters = { crystals = 100 } })
    s:sample(4, sample{ counters = { kills = 6, crystals = 160 } })
    s:sample(5, sample{ counters = { kills = 6, crystals = 20 } }) s:leave(9)
    s:arrive{ island = 2, type = "Arena" }
    s:sample(0, sample{ counters = { kills = 8, crystals = 20 } })
    s:sample(3, sample{ counters = { kills = 10, crystals = 45 } }) s:leave(5)
    for _, r in ipairs{ s, stats.parse(s:text()) } do
        local a, b = r:counts(1), r:counts(2)
        eq(#a, 3) eq(a[1].kills, 0) eq(a[1].crystals, 100) eq(a[2].t, 4) eq(a[2].kills, 6) eq(a[2].crystals, 160) eq(a[3].crystals, 20)
        eq(#b, 2) eq(b[1].kills, 2) eq(b[2].kills, 4) eq(b[2].crystals, 45) -- (each island counts its own kills)
        eq(r:countsAt(1, 4.5).kills, 6) eq(r:countsAt(1, 1).crystals, 100)
        eq(r:crystals(1), 20) eq(r:crystals(2), 45)
    end
end

function tests.a_run_from_before_the_counts_were_noted()
    local text = full():text():gsub("cnt=[^\n]*\n", "")
    local r = stats.parse(text)
    eq(#r:counts(1), 0) eq(r:countsAt(1, 5), nil) eq(r:counters(1).kills, 9) eq(r:crystals(1), 0)
end

function tests.a_long_run_stays_small()
    local s, items = stats.new(), {}
    for i = 1, 40 do items[i] = item(def("Perk", "P" .. i), 3, i * 1.5) end
    for i = 1, 100 do
        s:arrive{ island = i, type = "Arena", came = "Arena, Damage", passed = { "Arena" } }
        for t = 0, 60 do s:sample(t, sample{ items = items, health = 50 + t % 40, counters = { kills = i * t } }) end
        s:leave(60)
    end
    local at = os.clock()
    local text = s:text()
    assert(#text < 500000, #text .. " bytes")
    assert(os.clock() - at < 0.5, "slow") assert(stats.parse(text))
end

function tests.what_is_counted_between_islands_belongs_to_the_next()
    local s = run()
    s:sample(0, sample{ counters = { crystals = 10 } })
    s:sample(5, sample{ counters = { kills = 20, crystals = 50 } }) s:leave(5)
    s:arrive{ island = 2, type = "Arena" }
    s:sample(0, sample{ counters = { kills = 23, crystals = 30 } })
    s:sample(5, sample{ counters = { kills = 50, crystals = 40 } }) s:leave(5)
    eq(s:counters(1).kills, 20) eq(s:counters(2).kills, 30) eq(s:soFar(2, "kills"), 50)
    eq(s:counters(1).earned, 40) eq(s:counters(2).earned, 10) eq(s:counters(2).spent, 20)
end

function tests.a_total_that_fell_did_not_grow()
    local s = run()
    s:sample(0, sample{ items = { item(FORT, 1, 40), item(TURBO, 1, 1) } })
    s:sample(5, sample{ items = { item(FORT, 1, 10), item(TURBO, 1, 2) } }) s:leave(6)
    eq(#s:growth(1), 1) eq(s:growth(1)[1].def.name, "Turbo Ring")
end

function tests.text_read_and_written_again_is_the_same()
    local text = full():text()
    local s = stats.parse(text)
    eq(s:text(), text)
    s:truncate(2) s:arrive{ island = 2, type = "Shop" } s:sample(0, sample{}) s:leave(3)
    s:arrive{ island = 3, type = "Arena" } s:sample(0, sample{})
    local again = stats.parse(s:text())
    eq(#again.islands, 3) eq(again.islands[2].type, "Shop") eq(again.islands[2].length, 3)
end

local bad = {}
for name, fn in pairs(tests) do local ok, err = pcall(fn) if not ok then bad[#bad + 1] = name .. ": " .. tostring(err) end end
if #bad > 0 then table.sort(bad) error("\n" .. table.concat(bad, "\n")) end
