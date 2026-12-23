-- Playing the game from a script: start a run, fight, take portals. Only used by the test scenarios.
local drive = {}

local here = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/"):match("^(.*)/")
drive.options = {}
for line in io.lines(here .. "/OPTIONS") do
    local k, v = line:match("^(%w+)=(.*)$")
    if k then drive.options[k] = v end
end
drive.start = tonumber(drive.options.START)
drive.headless = drive.options.HEADLESS == "1"

function drive.log(fmt, ...) print("[RT] " .. string.format(fmt, ...) .. "\n") end
-- Keys and mouse, done by the runner about a second later; e.g. drive.input("KEY W 1000"). See tools/input.ps1.
function drive.input(what) drive.log("INPUT %s", what) end
-- A picture; without a window the game makes it itself, and the runner gives it its name at the end.
function drive.shot(name)
    drive.log("SHOT %s", name)
    if drive.options.OFFSCREEN == "1" then drive.console("shot showui") end
end

local function valid(o) return o ~= nil and o:IsValid() end
drive.valid = valid
function drive.all(class)
    local list = {}
    for _, o in ipairs(FindAllOf(class) or {}) do
        if valid(o) and not o:GetFullName():find("Default__", 1, true) then list[#list + 1] = o end
    end
    return list
end
function drive.statics() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end
function drive.kismet() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end

-- (asked from the engine each time, never kept: see game.lua of the mod)
local engine
local function world()
    engine = engine or drive.all("GameEngine")[1]
    local viewport = engine and engine.GameViewport
    local w = valid(viewport) and viewport.World
    return valid(w) and w or nil
end
function drive.gs()
    local w = world()
    local gs = w and w.GameState
    return valid(gs) and gs:IsA("/Script/CrabChampions.CrabGS") and gs:HasAuthority() and not gs:IsActorBeingDestroyed() and gs or nil
end
function drive.pc()
    local w = world()
    local instance = w and w.OwningGameInstance
    local player = valid(instance) and #instance.LocalPlayers > 0 and instance.LocalPlayers[1]
    local pc = valid(player) and player.PlayerController
    return valid(pc) and pc:IsA("/Script/CrabChampions.CrabPC") and pc:HasAuthority() and not pc:IsActorBeingDestroyed() and pc or nil
end
function drive.pawn() local c = drive.pc() local p = c and c.Pawn return valid(p) and p or nil end
function drive.time() local g = drive.gs() return g and g:GetServerWorldTimeSeconds() or -1 end
function drive.console(command) drive.kismet():ExecuteConsoleCommand(drive.pc(), command, drive.pc()) end
function drive.recording()
    local c = drive.pc()
    local world = c and c:GetWorld()
    return world ~= nil and valid(world) and valid(world.DemoNetDriver)
end

-- The runner reads these lines.
local finished = false
function drive.finish(ok, text)
    if finished then return end
    finished = true
    drive.log("RESULT %s %s", ok and "PASS" or "FAIL", text or "")
end
function drive.nextStart() finished = true drive.log("NEXT") end

local checks, bad = 0, 0
function drive.check(ok, what, detail)
    checks = checks + 1
    if not ok then bad = bad + 1 end
    drive.log("%s %s%s", ok and "ok  " or "FAIL", what, detail and " (" .. detail .. ")" or "")
    return ok
end
-- In start 1 of two: did a check fail? Then this ends the test.
function drive.finishedBadly()
    if bad > 0 then drive.finishChecks() end
    return bad > 0
end
function drive.finishChecks() drive.finish(bad == 0 and checks > 0, string.format("%d checks, %d failed", checks, bad)) end

-- steps: { { "name", fn, seconds }, ... }. fn runs twice a second until it returns true (go on), "stop", or its
-- time (default 30 s) is over, which fails the test.
function drive.run(steps)
    local i, since = 1, 0
    local function tick()
        if finished then return end
        local s = steps[i]
        if not s then return drive.finishChecks() end
        if since == 0 then drive.log("- %s", s[1]) end
        local ok, r = pcall(s[2], since)
        if not ok then return drive.finish(false, s[1] .. ": " .. tostring(r)) end
        if r == "stop" then return end
        since = since + 0.5
        if r then i, since = i + 1, 0
        elseif since > (s[3] or 30) then return drive.finish(false, "stuck at: " .. s[1]) end
        ExecuteInGameThreadWithDelay(500, tick)
    end
    ExecuteInGameThreadWithDelay(500, tick)
end

function drive.inLobby()
    local g = drive.gs()
    if not (g and g.CurrentIsland == 0 and drive.pawn()) then return false end
    for _, p in ipairs(drive.all("CrabPortal")) do if p:HasAuthority() then return true end end
    return false
end

function drive.newRun()
    for _, p in ipairs(drive.all("CrabPortal")) do
        if p:HasAuthority() and p:GetFName():ToString():find("NewRun", 1, true) then drive.pawn():ServerInteract(p) return true end
    end
end

-- The crab cannot be hurt: no test may reach the end screen.
function drive.protect()
    local p = drive.pawn()
    if p then p.bIsInvulnerable = true p.HC.bCanBeEliminated = false end
end

function drive.enemies()
    local list = {}
    for _, e in ipairs(drive.all("CrabEnemyC")) do if e:HasAuthority() and not e.bIsEliminated then list[#list + 1] = e end end
    return list
end

function drive.aimAtNearest()
    local pawn, best, bestD = drive.pawn(), nil, math.huge
    if not pawn then return end
    local me = pawn:K2_GetActorLocation()
    for _, e in ipairs(drive.enemies()) do
        local l = e:K2_GetActorLocation()
        local d = (l.X - me.X) ^ 2 + (l.Y - me.Y) ^ 2
        if d < bestD then best, bestD = l, d end
    end
    if not best then return end
    local dx, dy, dz = best.X - me.X, best.Y - me.Y, best.Z - me.Z
    drive.pc():SetControlRotation({ Pitch = math.deg(math.atan(dz, math.sqrt(dx * dx + dy * dy))), Yaw = math.deg(math.atan(dy, dx)), Roll = 0 })
end

local target
RegisterHook("/Script/CrabChampions.CrabPlayerC:ServerDealDamage", function(_, param)
    if not target then return end
    pcall(function()
        local list = param:get()
        if list:GetArrayNum() ~= 0 then return end
        local _ = list[1]
        local hit = list[1]
        hit.DamagedActor, hit.Damage, hit.CrabDamageType, hit.DamagingC = target, 90000, 1, drive.pawn()
    end)
end)
-- (many hits below 100,000: one bigger hit would count for a Steam achievement if the run ever ended)
function drive.kill(enemy)
    target = enemy
    if enemy.EnemyBuff == 1 then enemy.EnemyBuff = 0 end -- (Shielded: these hits would do nothing)
    if enemy.HC.HealthInfo.CurrentHealth > 1e8 then enemy.HC.HealthInfo.CurrentHealth = 1 end -- (see drive.toughen)
    for _ = 1, 40 do
        if enemy.bIsEliminated then break end
        pcall(function() drive.pawn():ServerDealDamage({}) end)
    end
    target = nil
end

-- Equips a weapon by its asset's name, e.g. "Minigun".
function drive.equip(name)
    local path = "/Game/Blueprint/Weapon/" .. name .. "/DA_Weapon_" .. name
    local full = path .. ".DA_Weapon_" .. name
    local da = StaticFindObject(full)
    if not valid(da) then pcall(LoadAsset, path) da = StaticFindObject(full) end
    if not valid(da) then return false end
    local ps = drive.pc().PlayerState
    ps:ServerEquipInventory(da, ps.AbilityDA, ps.MeleeDA)
    return true
end

local MODS = { "Common/DA_WeaponMod_DoubleShot", "Epic/DA_WeaponMod_TripleShot", "Epic/DA_WeaponMod_ArcShot",
    "Epic/DA_WeaponMod_XShot", "Legendary/DA_WeaponMod_SquareShot", "Common/DA_WeaponMod_RapidFire",
    "Epic/DA_WeaponMod_Supercharged", "Epic/DA_WeaponMod_DaggerArc", "Legendary/DA_WeaponMod_FireballShot",
    "Epic/DA_WeaponMod_ThornShot", "Legendary/DA_WeaponMod_TorpedoShot", "Common/DA_WeaponMod_EfficientShot" }
-- Many weapon mods: about 150 shots a second with the first weapon.
function drive.giveMods()
    local ps = drive.pc().PlayerState
    for _, m in ipairs(MODS) do
        local path = "/Game/Blueprint/Pickup/WeaponMod/" .. m
        local full = path .. "." .. m:match("[^/]+$")
        local da = StaticFindObject(full)
        if not drive.valid(da) then pcall(LoadAsset, path) da = StaticFindObject(full) end
        local n = #ps.WeaponMods + 1
        local _ = ps.WeaponMods[n]
        ps.WeaponMods[n].WeaponModDA = da
        ps.WeaponMods[n].InventoryInfo.Level = 5
    end
    ps.NumWeaponModSlots = 24
    ps:OnRep_Inventory()
    return true
end
-- Enemies that last.
function drive.toughen()
    for _, e in ipairs(drive.enemies()) do e.HC.HealthInfo.CurrentMaxHealth = 1e9 e.HC.HealthInfo.CurrentHealth = 1e9 end
end

local STARTED, CLEARED = 3, 4 -- ECrabMatchState
function drive.isCleared() local g = drive.gs() return g ~= nil and g.MatchState == CLEARED end
function drive.isStarted() local g = drive.gs() return g ~= nil and g.MatchState == STARTED end

-- Call until it returns true: kills whatever is there.
function drive.clearIsland(since)
    drive.protect()
    if since >= 10 and since % 10 == 0 then -- what is left?
        local pawn = drive.pawn():K2_GetActorLocation()
        drive.log("still here after %d s: match state %s, crab at %.0f,%.0f,%.0f", since, tostring(drive.gs().MatchState), pawn.X, pawn.Y, pawn.Z)
        for _, e in ipairs(drive.enemies()) do
            local l = e:K2_GetActorLocation()
            drive.log("  %s at %.0f,%.0f,%.0f health %.0f buff %s", e:GetClass():GetFName():ToString(),
                l.X, l.Y, l.Z, e.HC.HealthInfo.CurrentHealth, tostring(e.EnemyBuff))
        end
    end
    -- (a shop is never "cleared": its portal is there from the start)
    if drive.isCleared() or drive.gs().CurrentIslandType == 9 then return true end
    if drive.isStarted() then for _, e in ipairs(drive.enemies()) do drive.kill(e) end end
    return false
end

-- Call until it returns true: loots the chests, then enters a portal (these kinds first, never a Gauntlet).
local PREFER = { [12] = 9, [11] = 9, [10] = 8, [9] = 7, [4] = 5, [5] = 2, [7] = 0 } -- ECrabIslandType -> score
if drive.options.PORTAL then PREFER[tonumber(drive.options.PORTAL)] = 20 end
function drive.takePortal(since)
    drive.protect()
    local best
    for _, p in ipairs(drive.all("CrabPortal")) do
        local score = p:HasAuthority() and (PREFER[p.IslandType] or 1)
        if score and (not best or score > best.score) then best = { portal = p, score = score } end
    end
    if best then drive.pawn():ServerInteract(best.portal) return true end
    if since % 3 == 1 then drive.pawn():ServerAutoLoot() end
    return false
end

-- Leaves a run the way the game's menu does: by opening the lobby's map again.
function drive.quitToLobby()
    local statics = drive.statics()
    statics:OpenLevel(drive.pawn(), FName(statics:GetCurrentLevelName(drive.pawn(), true):ToString()), true, "")
    return true
end

-- Finds a text on the mod's screens: { x, y, w, h } of its place in layout units, or nil. all: any that contains it.
function drive.textAt(text, all)
    for _, block in ipairs(drive.all("TextBlock")) do
        if block:GetFName():ToString():find("CrabReplay_", 1, true) == 1 then
            local shown = block:GetText():ToString()
            if shown == text or all and shown:find(text, 1, true) then
                local part = block
                while valid(part) and not (valid(part.Slot) and part.Slot:IsA("/Script/UMG.CanvasPanelSlot")) do part = part:GetParent() end
                local canvas = valid(part) and part:GetParent()
                if valid(canvas) and canvas:GetOuter():GetOuter():IsInViewport() and canvas:GetOuter():GetOuter():GetVisibility() ~= 1 then -- (canvas, widget tree, screen)
                    local o = part.Slot.LayoutData.Offsets
                    return { x = o.Left, y = o.Top, w = o.Right, h = o.Bottom }, shown
                end
            end
        end
    end
end

-- Clicks on a place given in layout units, with the real mouse.
function drive.clickAt(x, y)
    local width, height = require("ui").size()
    drive.input(string.format("CLICK %.4f %.4f", x / width, y / height))
end
function drive.clickText(text, all)
    local r = drive.textAt(text, all)
    if not r then return false end
    drive.clickAt(r.x + r.w / 2, r.y + r.h / 2)
    return true
end

-- A whole start 1: records 35 s on each of two islands, with a crab that keeps running. save: also presses the key.
function drive.recordTwoIslands(save)
    local angle = 0
    LoopInGameThreadWithDelay(1, function()
        pcall(function()
            if drive.gs().CurrentIsland == 0 then return end
            angle = angle + 0.004
            drive.pawn():AddMovementInput({ X = math.cos(angle), Y = math.sin(angle), Z = 0 }, 1, true)
        end)
    end)
    local function fight(t) drive.protect() if t == 0 then drive.toughen() end return t >= 35 end
    drive.run{
        { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun },
        { "island 1", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.recording() and #drive.enemies() > 0 end, 40 },
        { "save", function(t)
            if not save then return true end
            if t == 0 then drive.input("REALKEY F9") end
            drive.protect()
            return require("list").runs()[1].saved
        end, 15 },
        { "run around", fight, 50 }, { "clear it", drive.clearIsland, 90 }, { "take a portal", drive.takePortal, 40 },
        { "island 2", function() drive.protect() return drive.gs().CurrentIsland == 2 and drive.recording() end, 40 },
        { "run around again", fight, 50 }, { "clear it too", drive.clearIsland, 90 }, { "take a portal again", drive.takePortal, 40 },
        { "next start", function(t) drive.protect() if t < 3 then return end drive.nextStart() return "stop" end },
    }
end

return drive
