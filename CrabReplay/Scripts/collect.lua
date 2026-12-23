--[[
    Collects the stats of the run being played: reads the game four times a second into stats.lua, listens to what
    the game reports about pickups and portals, and keeps the file next to the recordings up to date.

    Searching all objects of a class is slow, so that is only done when something was picked up or a portal taken.
--]]
local game = require("game")
local log = require("log")
local files = require("files")
local stats = require("stats")
local library = require("library")
local collect = {}

local LISTS = { { "WeaponMods", "WeaponModDA", "WeaponMod" }, { "AbilityMods", "AbilityModDA", "AbilityMod" },
    { "MeleeMods", "MeleeModDA", "MeleeMod" }, { "Perks", "PerkDA", "Perk" }, { "Relics", "RelicDA", "Relic" } }
local EQUIP = { { "WeaponDA", "Weapon" }, { "AbilityDA", "Ability" }, { "MeleeDA", "Melee" } }
local AFTER_MS = 200 -- after a pickup the other offers close, and a chest opens

local run            -- the stats being collected, or nil
local file           -- where they are kept
local arrivedAt      -- the world's time on arriving at this island; nil in between
local taken, passed  -- the portal just taken, as text, and the others
local offers = {}    -- the offers on this island already noted as left behind

-- "RelicChest" -> "Relic Chest"
local function words(name) return (name:gsub("(%l)(%u)", "%1 %2")) end

local function describe(da, kind)
    local path = da:GetFullName():match("^%S+ ([^.]+)") or ""
    return { kind = kind, path = path, name = da.Name:ToString(), rarity = game.enumName("ECrabRarity", da.Rarity) }
end

-- What a portal leads to: "Arena, Damage, Flawless, 2 challenges". info has the loot, blessing and challenges.
local function portalText(islandType, info)
    local parts = { words(game.enumName("ECrabIslandType", islandType)) }
    for _, f in ipairs{ { "ECrabLootPool", info.RewardLootPool }, { "ECrabBlessing", info.Blessing } } do
        local name = game.enumName(f[1], f[2])
        if name ~= "None" then parts[#parts + 1] = words(name) end
    end
    local n = #info.ChallengeModifiers
    if n > 0 then parts[#parts + 1] = n .. (n == 1 and " challenge" or " challenges") end
    return table.concat(parts, ", ")
end

-- Descriptions stay the same, so each item is only looked up once per run.
local known = {}
local function lookUp(da, kind)
    local name = kind .. da.Name:ToString()
    known[name] = known[name] or describe(da, kind)
    return known[name]
end

local function readGame(ps)
    local items, equip = {}, {}
    for _, l in ipairs(LISTS) do
        local list = ps[l[1]]
        for i = 1, #list do
            local da, info = list[i][l[2]], list[i].InventoryInfo
            if game.valid(da) then
                local enh = {}
                for n = 1, #info.Enhancements do enh[n] = words(game.enumName("ECrabEnhancementType", info.Enhancements[n])) end
                items[#items + 1] = { def = lookUp(da, l[3]), level = info.Level, total = info.AccumulatedBuff, enh = table.concat(enh, ", ") }
            end
        end
    end
    for i, e in ipairs(EQUIP) do
        local da = ps[e[1]]
        equip[i] = game.valid(da) and lookUp(da, e[2]) or false
    end
    local h = ps.HealthInfo
    return { health = h.CurrentHealth, max = h.CurrentMaxHealth, plates = h.CurrentArmorPlates, front = h.CurrentArmorPlateHealth,
        items = items, equip = equip,
        slots = { ps.NumWeaponModSlots, ps.NumAbilityModSlots, ps.NumMeleeModSlots, ps.NumPerkSlots },
        counters = { kills = ps.Eliminations, dealt = ps.DamageDealt, taken = ps.DamageTaken, crystals = ps.Crystals,
            buys = ps.NumShopPurchases, rerolls = ps.NumShopRerolls, salvages = ps.NumTimesSalvaged, totems = ps.NumTotemsDestroyed } }
end

-- Seconds on this island; nil when the game is elsewhere already. Back in the lobby everything is counted anew, and a
-- new world has a new clock: none of that belongs to the island.
local function clock()
    local is = run and arrivedAt and run.islands[#run.islands]
    local state = is and game.state()
    local now = state and state.island == is.island and game.worldTime()
    local t = now and now - arrivedAt
    return t and t >= is.length and t or nil
end

-- Reads the game now. Call often.
function collect.poll()
    local t, ps = clock(), game.playerState()
    if run and t and ps then run:sample(t, readGame(ps)) end
end

-- Writes what there is so far.
function collect.write()
    if run and #run.islands > 0 and not files.writeStats(file, run:text()) then log.info("the stats could not be written") end
end

function collect.newRun(id)
    run, file, arrivedAt, taken, passed, known = stats.new(), library.statsFile(id), nil, nil, nil, {}
end

-- A run goes on at this island; what was noted about it and later ones is replaced.
function collect.continued(id, island)
    collect.newRun(id)
    local text = files.readStats(file)
    run = stats.parse(text) or run
    run:truncate(island)
    log.info("stats of %d earlier islands", #run.islands)
end

-- e = { island, type, map }
function collect.arrived(e)
    if not run then return end
    run:arrive{ island = e.island, type = e.type, map = e.map, came = taken, passed = passed }
    taken, passed, offers = nil, nil, {}
    arrivedAt = game.worldTime()
    collect.poll()
end

function collect.map(map) if run then run:setMap(map) end end

function collect.left()
    if not run or not arrivedAt then return end
    collect.poll()
    run:leave(clock() or run.islands[#run.islands].length) -- (or when it was last seen)
    arrivedAt = nil
    collect.write()
end

-- The run is over, or is not one to collect.
function collect.stop() run, file, arrivedAt = nil, nil, nil end

-- The stats of the run being played, or nil.
function collect.current()
    if not run or #run.islands == 0 then return nil end
    pcall(collect.poll)
    return run
end

function collect.running() return run ~= nil and #run.islands > 0 end

function collect.has(id) return files.io().size(library.statsFile(id)) ~= nil end

-- The stats of a run in the list, or nil if it has none.
function collect.load(id) return stats.parse((files.readStats(library.statsFile(id)))) end

local function lookAtOffers()
    local t = run and clock()
    if not t then return end
    for _, o in ipairs(game.all("CrabInteractPickup")) do
        local da = o.PickupInfo.PickupDA
        local name = o:GetFName():ToString()
        if game.valid(da) and o.bIsPickupDeactivated and o.NumTimesPickedUp == 0 and not offers[name] then
            offers[name] = true
            run:leftBehind(t, describe(da, game.enumName("ECrabPickupType", da.PickupType)))
        end
    end
end

local function later(what, fn) ExecuteInGameThreadWithDelay(AFTER_MS, log.guarded(what, fn)) end

-- What the player interacts with. The game says nothing about chests, consumables and the portals not taken.
local touched = {}

function touched.CrabChest(chest)
    if chest.ChestOpenState ~= 0 then return end
    local name = words(game.enumName("ECrabLootPool", chest.LootPool)) -- (its Name is not filled in)
    if not name:find("Chest$") then name = name .. " Chest" end
    later("chest", function()
        local t = run and clock()
        if t and game.valid(chest) and chest.ChestOpenState ~= 0 then run:chest(t, name) end
    end)
end

function touched.CrabInteractPickup(offer)
    local da, times = offer.PickupInfo.PickupDA, offer.NumTimesPickedUp
    if not game.valid(da) or offer.bIsPickupDeactivated or game.enumName("ECrabPickupType", da.PickupType) ~= "Consumable" then return end
    local item = describe(da, "Consumable")
    later("consumable", function()
        local t = run and clock()
        local gone = not game.valid(offer) or offer:IsActorBeingDestroyed() or offer.bIsPickupDeactivated or offer.NumTimesPickedUp > times
        if not t or not gone then return end -- (not enough crystals, or no room for more armor)
        run:pickup(t, item, 1)
        lookAtOffers()
    end)
end

-- (the others vanish before the game reports the choice)
function touched.CrabPortal(portal)
    local others = {}
    for _, p in ipairs(game.all("CrabPortal")) do
        if p:HasAuthority() and not p:IsActorBeingDestroyed() and p:GetAddress() ~= portal:GetAddress() then
            others[#others + 1] = portalText(p.IslandType, p.PortalInfo)
        end
    end
    if #others > 0 or not passed then passed = others end -- (pressed again, the others are gone)
end

-- Call once.
function collect.listen()
    RegisterHook("/Script/CrabChampions.CrabPC:ClientOnPickedUpPickup", log.guarded("pickup", function(_, da, level)
        local t, item = run and clock(), da:get()
        if not t or not game.valid(item) then return end
        run:pickup(t, describe(item, game.enumName("ECrabPickupType", item.PickupType)), level:get())
        later("offers", lookAtOffers)
    end))
    RegisterHook("/Script/CrabChampions.CrabPC:ClientOnEnteredPortal", log.guarded("portal choice", function(_, info)
        if run then taken = portalText(info:get().IslandType, info:get()) end
    end))
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ServerInteract", log.guarded("interact", function(_, target)
        local what = target:get()
        if not run or not clock() or not game.valid(what) then return end
        for class, look in pairs(touched) do if what:IsA("/Script/CrabChampions." .. class) then look(what) end end
    end))
end

return collect
