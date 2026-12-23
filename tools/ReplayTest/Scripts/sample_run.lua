-- Made-up stats for looking at the timeline without playing: sample.run(islands, items at the start).
local stats = require("stats")
local sample = {}

local function def(kind, folder, id, name, rarity) return { kind = kind, name = name, rarity = rarity or "Common", path = "/Game/Blueprint/Pickup/" .. folder .. "/" .. (rarity or "Common") .. "/DA_" .. kind .. "_" .. id } end
local function perk(id, name, rarity) return def("Perk", "Perk", id, name, rarity) end
local I = {
    fort = perk("Fortitude", "Fortitude"), lift = perk("Weightlifter", "Weightlifter"), hot = perk("HotShot", "Hot Shot"), pay = perk("Paycheck", "Paycheck"),
    temper = perk("Tempered", "Tempered"), loot = perk("StreamerLoot", "Streamer Loot"), scav = perk("Scavenger", "Scavenger"), core = perk("LiquidCore", "Liquid Core"),
    random = def("WeaponMod", "WeaponMod", "RandomShot", "Random Shot"), heal = def("WeaponMod", "WeaponMod", "HealthShot", "Health Shot", "Epic"),
    triple = def("WeaponMod", "WeaponMod", "TripleShot", "Triple Shot", "Epic"), turbo = def("Relic", "Relic", "TurboRing", "Turbo Ring", "Epic"),
    vigor = def("Relic", "Relic", "RingOfVigor", "Ring Of Vigor"), armor = def("Consumable", "Consumable", "Armor", "Armor"),
}
local WEAPON = { kind = "Weapon", name = "Auto Rifle", path = "/Game/Blueprint/Weapon/AutoRifle/DA_Weapon_AutoRifle", rarity = "Common" }
-- type, seconds, kills, portal, passed, picks { at, item, or -item to drop }, hits { at, health lost }, armor bought
local PLAN = {
    { "Arena", 62, 17, nil, {}, { "fort", "lift" }, {} },
    { "Arena", 71, 29, "Arena, Critical", { "Arena, Skill, 2 challenges", "Demolition, Spiked Chest", "Arena, Upgrade" }, { "hot", "armor" }, { 18 } },
    { "Arena", 80, 56, "Arena, Elemental, Flawless", { "Arena, Health", "Arena, Damage" }, { "random", "pay" }, { 62, 38 } },
    { "Shop", 48, 0, "Shop", { "Arena, Speed", "Arena, Economy" }, { "temper", "armor", "turbo", "heal", "hot", "loot" }, {} },
    { "Horde", 118, 94, "Horde, Luck, 1 challenge", { "Boss", "Crab Island", "Parkour, Relic Chest, Gilded" }, { "-lift", "loot" }, { 60, 200, 110, 90, 130, 82, 41 } },
    { "Arena", 92, 61, "Arena, Damage", { "Arena, Health", "Arena, Skill" }, { "triple", "temper" }, { 64, 31 } },
    { "Elite", 104, 23, "Elite, Key Chest, Flawless", { "Gauntlet, Random", "Loop", "Arena, Epic Chest" }, { "vigor", "armor", "scav" }, { 55, 55, 37 } },
    { "Arena", 85, 72, "Arena, Health", { "Arena, Speed", "Arena, Economy" }, { "core" }, { 180, 230, 190, 25 } },
}

function sample.run(islands, extra)
    local s, owned = stats.new(), {}
    local health, max, plates, front = 250, 250, 0, 0
    local c = { kills = 0, dealt = 0, taken = 0, crystals = 0, buys = 0, rerolls = 0, salvages = 0, totems = 0 }
    for i = 1, extra or 0 do owned[i] = { def = perk("Extra" .. i, "Item Number " .. i), level = i % 4 + 1, total = i % 3 * 40, enh = "" } end
    local function find(d) for i, o in ipairs(owned) do if o.def == d then return i end end end
    local function cap() local i = find(I.temper) return 100 * (1 + (i and owned[i].level or 0)) end
    local function note(t)
        local items, counters = {}, {}
        for i, o in ipairs(owned) do items[i] = { def = o.def, level = o.level, total = o.total, enh = o.enh } end
        for k, v in pairs(c) do counters[k] = v end
        s:sample(t, { health = health, max = max, plates = plates, front = front, counters = counters, equip = { WEAPON }, slots = { 8, 8, 8, 8 }, items = items })
    end
    for i = 1, islands do
        local p = PLAN[(i - 1) % #PLAN + 1]
        s:arrive{ island = i, type = p[1], map = (i <= 4 and "Tropical_" or "Arctic_") .. p[1] .. "_A", came = i > 1 and (p[4] or "Arena") or nil, passed = p[5] }
        note(0)
        local killed, ticks, n = c.kills, 15, 0
        local function fight(share) -- kills and crystals come bit by bit
            while n < ticks and n / ticks < share do
                n = n + 1
                local now = killed + p[3] * n // ticks
                c.kills, c.crystals = now, c.crystals + (now - c.kills) * 7
                note(p[2] * 0.8 * n / ticks)
            end
        end
        for k, hit in ipairs(p[7]) do
            local t = p[2] * 0.75 * k / #p[7]
            fight(t / (p[2] * 0.8) - 1 / ticks)
            c.taken = c.taken + hit
            if plates > 0 then
                front = front - hit
                if front <= 0 then plates = plates - 1 front = plates > 0 and cap() or 0 end
            else health = math.max(20, health - hit) end
            note(t)
        end
        fight(1)
        c.dealt = c.dealt + p[3] * 95
        if p[1] == "Arena" then
            for _, o in ipairs(owned) do
                if o.def == I.fort then o.total = o.total + 40 max = max + 40 health = health + 40 end
                if o.def == I.pay then o.total = o.total + 140 end
                if o.def == I.turbo then o.total = o.total + 0.03 end
            end
        end
        note(p[2] * 0.85)
        for n, name in ipairs(p[6]) do
            local lose, item = name:match("^(%-?)(%a+)$")
            local d, t = I[item], p[2] * (0.86 + 0.02 * n)
            local at = find(d)
            if p[1] == "Shop" then c.crystals = c.crystals - c.crystals // 4 end
            if lose == "-" then if at then table.remove(owned, at) end
            elseif item == "armor" then plates = math.min(6, plates + 2) if front <= 0 then front = cap() end s:pickup(t, d, 1)
            elseif at then owned[at].level = owned[at].level + 1
            else owned[#owned + 1] = { def = d, level = 1, total = 0, enh = item == "random" and "Bouncing, Sticky" or "" } end
            note(t)
        end
        s:leftBehind(p[2] * 0.95, I.scav)
        s:leave(p[2])
    end
    return s
end

return sample
