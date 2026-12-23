-- The stats of a run over three islands, the second a shop: what the mod kept equals what the game says.
local drive, files, stats, library = require("drive"), require("files"), require("stats"), require("library")
local valid = drive.valid
local LISTS = { { "WeaponMods", "WeaponModDA" }, { "AbilityMods", "AbilityModDA" }, { "MeleeMods", "MeleeModDA" }, { "Perks", "PerkDA" }, { "Relics", "RelicDA" } }
local FIELDS = { kills = "Eliminations", dealt = "DamageDealt", taken = "DamageTaken", buys = "NumShopPurchases", rerolls = "NumShopRerolls", salvages = "NumTimesSalvaged", totems = "NumTotemsDestroyed" }
local function ps() return drive.pc().PlayerState end
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end
local function on(n) return function(t) drive.protect() return island() == n and drive.isStarted() and t >= 2 end end
local function owned()
    local out = {}
    for _, l in ipairs(LISTS) do
        local a = ps()[l[1]]
        for i = 1, #a do out[#out + 1] = string.format("%s %d %.2f", a[i][l[2]].Name:ToString(), a[i].InventoryInfo.Level, a[i].InventoryInfo.AccumulatedBuff) end
    end
    table.sort(out)
    return table.concat(out, "; ")
end
local truth, before = {}, {}
local function remember(n) return { "what the game says", function(t)
    drive.protect()
    if t < 1 then return end
    local p, h = ps(), ps().HealthInfo
    local now = { items = owned(), health = h.CurrentHealth, max = h.CurrentMaxHealth, plates = h.CurrentArmorPlates, crystals = p.Crystals, counters = {} }
    for k, f in pairs(FIELDS) do now.counters[k] = p[f] - (before[k] or 0) before[k] = p[f] end
    truth[n] = now
    return true
end } end
local function give(kind, field, path)
    local full = path .. "." .. path:match("[^/]+$")
    local da = StaticFindObject(full)
    if not valid(da) then pcall(LoadAsset, path) da = StaticFindObject(full) end
    local a = ps()[kind]
    local n = #a + 1
    local _ = a[n]
    a[n][field] = da
    a[n].InventoryInfo.Level = 1
end
local function reach(o)
    drive.pawn():K2_SetActorLocation(o:K2_GetActorLocation(), false, {}, true)
end
local used, salvaged = {}, false
local function loot(t) -- opens every chest, takes one item of each, salvages one
    drive.protect()
    if t > 6 then return true end
    for _, class in ipairs{ "CrabChest", "CrabInteractPickup" } do
        for _, o in ipairs(drive.all(class)) do
            local k = o:GetFName():ToString()
            local free = class == "CrabChest" and o.Cost == 0 and o.ChestOpenState == 0 or class ~= "CrabChest" and t > 2.5 and o.PickupInfo.Cost == 0 and not o.bIsPickupDeactivated
            if free and not used[k] then
                used[k] = true
                reach(o)
                if class ~= "CrabChest" and not salvaged then salvaged = true drive.pawn():ServerSalvage(o) else drive.pawn():ServerInteract(o) end
                return
            end
        end
    end
end
local bought = 0
local function shop(t)
    drive.protect()
    if t == 0 then ps().Crystals = 50000 end
    if t > 9 then return true end
    for _, o in ipairs(drive.all("CrabTotem")) do
        local k = o:GetFName():ToString()
        if t > 5 and not used[k] then used[k] = true drive.log("totem %s %s", k, o.InteractMessage:ToString()) reach(o) drive.pawn():ServerInteract(o) return end
    end
    for _, o in ipairs(drive.all("CrabInteractPickup")) do
        local k = o:GetFName():ToString()
        if t > 1 and bought < 3 and not used[k] and o.PickupInfo.Cost > 0 and not o.bIsPickupDeactivated then
            used[k] = true bought = bought + 1
            if bought == 1 then -- (a real purchase of Armor)
                local path = "/Game/Blueprint/Pickup/Consumable/Common/DA_Consumable_Armor"
                pcall(LoadAsset, path)
                o.PickupInfo.PickupDA = StaticFindObject(path .. ".DA_Consumable_Armor")
            end
            drive.log("buying %s for %d", o.PickupInfo.PickupDA.Name:ToString(), o.PickupInfo.Cost)
            reach(o) drive.pawn():ServerInteract(o)
            return
        end
    end
end
local portals = 0
local function toShop(t)
    drive.protect()
    portals = 0
    for _, p in ipairs(drive.all("CrabPortal")) do if p:HasAuthority() then portals = portals + 1 end end
    for _, p in ipairs(drive.all("CrabPortal")) do
        if p:HasAuthority() then p.IslandType = 9 drive.pawn():ServerInteract(p) return true end
    end
    if t % 3 == 1 then drive.pawn():ServerAutoLoot() end
end

local text
local function compare()
    local id = require("list").runs()[1].id
    text = files.readStats(library.statsFile(id))
    local s = stats.parse(text)
    if not drive.check(s ~= nil and #s.islands >= 2, "the stats can be read", text and #text .. " bytes") then return true end
    for n, want in ipairs(truth) do
        local is = s.islands[n]
        local t = is.length
        for k, v in pairs(want.counters) do
            local got = s:counters(n)[k]
            drive.check(math.abs(got - v) <= math.max(0, v * 1e-6), string.format("island %d: %s", n, k), string.format("%s, game %s", got, v))
        end
        local counts = s:counts(n)
        drive.log("  %d notes of kills and crystals", #counts)
        drive.check(#counts > 0 and counts[#counts].kills == want.counters.kills and counts[#counts].crystals == want.crystals, "island " .. n .. ": the graphs end where the game does",
            #counts > 0 and string.format("%s kills, %s crystals, game %s, %s", counts[#counts].kills, counts[#counts].crystals, want.counters.kills, want.crystals))
        local inv, got = s:inventoryAt(n, t), {}
        for i, o in ipairs(inv.items) do got[i] = string.format("%s %d %.2f", o.def.name, o.level, o.total) end
        table.sort(got)
        drive.check(table.concat(got, "; ") == want.items, "island " .. n .. ": the inventory", table.concat(got, "; ") .. " / game " .. want.items)
        local v = s:vitalsAt(n, t)
        drive.check(v and math.abs(v.health - want.health) <= want.max * 0.011 and v.plates == want.plates, "island " .. n .. ": health and plates", v and v.health .. " " .. v.plates .. " front " .. v.front)
        local picks = {}
        for i, p in ipairs(s:picks(n)) do picks[i] = string.format("%.1f %s%s %s", p.t, p.lost and "-" or "", p.def.name, tostring(p.level)) end
        drive.log("island %d %s %s: came by %s, passed %s, length %.1f", n, is.type, tostring(is.map), tostring(is.came), table.concat(is.passed, " / "), is.length)
        drive.log("  picks: %s", table.concat(picks, "; "))
        for _, g in ipairs(s:growth(n)) do drive.log("  %s +%s", g.def.name, stats.amount(g.def, g.gain)) end
        for _, l in ipairs(is.left) do drive.log("  left %s", l.def.name) end
        for _, c in ipairs(is.chests) do drive.log("  chest %s at %.1f", c.name, c.t) end
    end
    drive.check(s.islands[2].type == "Shop" and s.islands[2].came ~= nil and #s.islands[2].passed == portals - 1, "the portal taken and the others", tostring(s.islands[2].came) .. ", " .. portals .. " portals")
    drive.check(s:counters(1).salvages == 1, "the salvage")
    local v = s:vitalsAt(2, s.islands[2].length)
    drive.check(v.plates == 2 and v.front == 100 and v.armor == 200, "armor: two plates of 100", v.plates .. " " .. v.front)
    drive.check(#s:picks(2) == 3 and s:picks(2)[1].def.name == "Armor", "armor counts as picked, once")
    drive.check(#s:picks(1) >= 4 and #s.islands[1].chests >= 1, "picks and chests of island 1")
    return true
end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun },
    { "island 1", on(1), 40 },
    { "items", function()
        give("Perks", "PerkDA", "/Game/Blueprint/Pickup/Perk/Common/DA_Perk_Fortitude")
        give("Perks", "PerkDA", "/Game/Blueprint/Pickup/Perk/Common/DA_Perk_Paycheck")
        give("Relics", "RelicDA", "/Game/Blueprint/Pickup/Relic/Epic/DA_Relic_TurboRing")
        return true
    end },
    { "clear 1", drive.clearIsland, 60 }, { "loot", loot, 12 }, remember(1), { "to a shop", toShop, 40 },
    { "island 2", function(t) drive.protect() return island() == 2 and t >= 4 end, 40 }, { "shopping", shop, 14 }, remember(2), { "on", drive.takePortal, 30 },
    { "island 3", on(3), 40 }, { "compare", compare },
}
