-- Collecting a run's stats: which moments of the game count. The game is a table here.
local world, written, hooks = nil, nil, {}
local function list(t) return t end
package.preload.log = function() return { info = function() end, guarded = function(_, f) return f end } end
package.preload.library = function() return { statsFile = function(id) return id end } end
package.preload.files = function()
    return { writeStats = function(_, text) written = text return true end, readStats = function() return written end }
end
package.preload.game = function()
    return {
        valid = function(o) return o and true or false end,
        worldTime = function() return world and world.time end,
        playerState = function() return world and world.ps end,
        state = function() return world and { island = world.island } end,
        enumName = function(_, v) return v end,
        all = function() return world.portals end,
    }
end
function RegisterHook(name, fn) hooks[name:match("[^:]+$")] = fn end
function ExecuteInGameThreadWithDelay(_, fn) fn() end
local collect, stats = require("collect"), require("stats")
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end

local function player(kills)
    return { WeaponMods = {}, AbilityMods = {}, MeleeMods = {}, Perks = {}, Relics = {},
        HealthInfo = { CurrentHealth = 100, CurrentMaxHealth = 100, CurrentArmorPlates = 0, CurrentArmorPlateHealth = 0 },
        NumWeaponModSlots = 1, NumAbilityModSlots = 1, NumMeleeModSlots = 1, NumPerkSlots = 1, Eliminations = kills, DamageDealt = 0,
        DamageTaken = 0, Crystals = 0, NumShopPurchases = 0, NumShopRerolls = 0, NumTimesSalvaged = 0, NumTotemsDestroyed = 0 }
end
local function play()
    world = { time = 100, island = 1, ps = player(0) }
    collect.newRun("run")
    collect.arrived{ island = 1, type = "Arena" }
    world.time, world.ps = 130, player(23)
    collect.poll()
end
local function kept() local s = stats.parse(written) return s.islands[1].length, s:counters(1).kills end
local function check(length, kills) local l, k = kept() eq(l, length) eq(k, kills) end

play() world.time = 131 collect.left() check(31, 23) -- left through a portal
play() world = { time = 3, island = 0, ps = player(0) } collect.left() check(30, 23) -- the lobby is there already
play() world = { time = 3, island = 0 } collect.left() check(30, 23)
play() world = nil collect.left() check(30, 23) -- between two worlds
play() world = { time = 3, island = 0, ps = player(0) } collect.poll() collect.left() check(30, 23)
play() world = { time = 3, island = 1, ps = player(0) } collect.poll() collect.left() check(30, 23) -- a new run already
play() world.island = 2 collect.left() check(30, 23) -- the next island counts already

-- the portals passed on are noted once: pressing the chosen one again, when the others are gone, changes nothing
local function portal(name)
    local p = { IslandType = name, PortalInfo = { RewardLootPool = "None", Blessing = "None", ChallengeModifiers = {} } }
    function p:IsA(class) return class:find("CrabPortal") ~= nil end
    function p:HasAuthority() return true end
    function p:IsActorBeingDestroyed() return false end
    function p:GetAddress() return self end
    return p
end
collect.listen()
play()
local a, b = portal("Arena"), portal("Shop")
local function press(p) hooks.ServerInteract(nil, { get = function() return p end }) end
world.portals = { a, b } press(a)
world.portals = { a } press(a)
collect.left()
world.island = 2
collect.arrived{ island = 2, type = "Arena" }
eq(table.concat(collect.current().islands[2].passed, ","), "Shop")
