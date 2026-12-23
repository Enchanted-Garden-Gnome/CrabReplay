-- Plays a short run whose stats trailer_stats.lua shows: enemies die one after another, the crab opens every chest, takes items,
-- shops, and loses some health and armor. No picture needed (headless). ISLANDS: how many.
local drive, files, library = require("drive"), require("files"), require("library")
local ISLANDS, SHOP = tonumber(drive.options.ISLANDS) or 8, 4
local function ps() return drive.pc().PlayerState end
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end
local used = {}
local function use(o) used[o:GetFName():ToString()] = true drive.pawn():K2_SetActorLocation(o:K2_GetActorLocation(), false, {}, true) drive.pawn():ServerInteract(o) end
local function new(o) return not used[o:GetFName():ToString()] end
local function loot(most) -- opens the chests, takes up to so many items
    local taken = 0
    return function(t)
        drive.protect()
        if t > 7 or taken >= most then return true end
        for _, o in ipairs(drive.all("CrabChest")) do if o.Cost == 0 and o.ChestOpenState == 0 and new(o) then use(o) return end end
        if t < 2 then return end
        for _, o in ipairs(drive.all("CrabInteractPickup")) do
            if o.PickupInfo.Cost == 0 and not o.bIsPickupDeactivated and new(o) then taken = taken + 1 use(o) return end
        end
    end
end
local bought = 0
local function shop(t)
    drive.protect()
    if t == 0 then ps().Crystals = ps().Crystals + 4000 bought = 0 end
    if t > 11 or bought >= 4 then return true end
    if t % 2 ~= 1 then return end
    for _, o in ipairs(drive.all("CrabInteractPickup")) do
        if o.PickupInfo.Cost > 0 and not o.bIsPickupDeactivated and new(o) then
            bought = bought + 1
            local id = bought == 1 and "Consumable/Common/DA_Consumable_Armor" or bought == 2 and "Perk/Common/DA_Perk_Tempered"
            if id then
                local path = "/Game/Blueprint/Pickup/" .. id
                pcall(LoadAsset, path)
                local da = StaticFindObject(path .. "." .. path:match("[^/]+$"))
                if drive.valid(da) then o.PickupInfo.PickupDA = da end
            end
            use(o)
            return
        end
    end
end
local function fight(n)
    return function(t)
        drive.protect()
        if not drive.isStarted() then return drive.isCleared() end
        local h, list = ps().HealthInfo, drive.enemies()
        if t % 1 == 0 and list[1] then drive.kill(list[1]) if #list > 12 then drive.kill(list[2]) end end
        if t > 2 and t % 3 == 0 then -- (a hit: this much is safe)
            local hc = drive.pawn().HC.HealthInfo
            local left = hc.CurrentHealth - hc.CurrentMaxHealth * (0.05 + 0.03 * ((n * 7 + t) % 4))
            if left > hc.CurrentMaxHealth * 0.3 then hc.CurrentHealth = left drive.pawn().HC:OnRep_HealthInfo() end
        end
        if t > 26 then return drive.clearIsland(t) end
    end
end
local function portal(n)
    return function(t)
        if n + 1 ~= SHOP then return drive.takePortal(t) end
        drive.protect()
        for _, p in ipairs(drive.all("CrabPortal")) do if p:HasAuthority() then p.IslandType = 9 drive.pawn():ServerInteract(p) return true end end
        if t % 3 == 1 then drive.pawn():ServerAutoLoot() end
    end
end
local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun } }
for n = 1, ISLANDS do
    local function add(s) steps[#steps + 1] = s end
    add{ "island " .. n, function(t) drive.protect() return island() == n and (n == SHOP or drive.isStarted()) and t >= 2 end, 40 }
    if n == SHOP then add{ "shopping", shop, 14 } else add{ "fight", fight(n), 60 } add{ "loot", loot(1 + n % 3), 12 } end
    add{ "a portal", portal(n), 40 }
end
steps[#steps + 1] = { "the stats", function(t)
    drive.protect()
    if t < 4 then return end
    local text = files.readStats(library.statsFile(require("list").runs()[1].id))
    return drive.check(text and require("stats").parse(text) ~= nil, "readable", text and #text) or true
end }
drive.run(steps)
