-- For a rewind: which way of giving an effect an age really gives it that age? Rows are ways, columns are ages, in a world
-- that stands still. Pictures: now_ right after, later_ a second later (nothing should have changed). Uses recordings (REUSE).
local drive, list = require("drive"), require("list")
require("settings").read(nil)
local player, camera, game = require("player"), require("camera"), require("game")
local ISLAND, FROM = tonumber(drive.options.ISLAND) or 18, tonumber(drive.options.FROM) or 12
local AGES = { 0.05, 0.15, 0.3, 0.6, 1.0 }
local clip
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do if c.map and c.island == ISLAND then clip = c end end end
if not clip then return drive.finish(false, "no such island") end
local function shot(n) drive.log("SHOT %s", n) game.console("shot showui") end

local function advance(c, age, step)
    c:ResetSystem()
    local n = math.max(1, math.floor(age / step + 0.5))
    c:AdvanceSimulation(n, age / n)
end
local WAYS = { -- (an effect the game runs in a batch with others ignores its own age: it has to be on its own, "solo")
    { "solo, desired age", function(c, age) c:SetForceSolo(true) c:SetAgeUpdateMode(1) c:SetSeekDelta(0.05) c:SetMaxSimTime(2) c:SetDesiredAge(age) end },
    { "solo, advance 1/60", function(c, age) c:SetForceSolo(true) advance(c, age, 1 / 60) end },
    { "solo, advance 1/15", function(c, age) c:SetForceSolo(true) advance(c, age, 1 / 15) end },
}
-- SAME=1: instead, is an effect the same each time it is built up to one age? All columns are that age, and later_ has
-- everything built up again. Upper row as it is, lower row with the effect told to be the same ("determinism").
if drive.options.SAME then
    AGES = { 0.3, 0.3, 0.3, 0.3, 0.3 }
    local function build(c, age) c:SetForceSolo(true) c:SetRandomSeedOffset(5) advance(c, age, 1 / 30) end
    WAYS = { { "as it is", build }, { "told to be the same", build, true } }
end
local function fix(asset, on)
    asset.EmitterHandles:ForEach(function(_, h)
        local e = h:get().Instance
        if game.valid(e) then e.bDeterminism = on e.RandomSeed = 7 end
    end)
end
local shown = {}
local function show(asset)
    for _, s in ipairs(shown) do s.c:SetVisibility(false, true) s.c:K2_DestroyComponent(s.c) end
    shown = {}
    local pc = game.controller()
    local cam = pc.PlayerCameraManager
    local l, yaw = cam:GetCameraLocation(), math.rad(cam:GetCameraRotation().Yaw)
    for row, way in ipairs(WAYS) do
        if drive.options.SAME then fix(asset, way[3] or false) end
        for column, age in ipairs(AGES) do
            local side = (column - 3) * 520
            local at = { X = l.X + math.cos(yaw) * 1700 - math.sin(yaw) * side, Y = l.Y + math.sin(yaw) * 1700 + math.cos(yaw) * side, Z = l.Z + 570 - row * 240 }
            local c = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary"):SpawnSystemAtLocation(pc, asset, at, { Pitch = 0, Yaw = 0, Roll = 0 }, { X = 0.5, Y = 0.5, Z = 0.5 }, false, true, 0, false)
            shown[#shown + 1] = { c = c, age = age, way = row }
        end
    end
    local spent = {}
    for _, s in ipairs(shown) do
        local t = os.clock()
        WAYS[s.way][2](s.c, s.age)
        spent[s.way] = (spent[s.way] or 0) + os.clock() - t
    end
    for row, way in ipairs(WAYS) do drive.log("%s: %.1f ms for 5", way[1], spent[row] * 1000) end
end

local opened, again = false, false
local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function() player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() opened = false end }, FROM) return true end },
    { "it plays", function(t) return t > 1 and opened and not player.busy() end, 30 },
    { "freeze", function()
        player.speed(0.001)
        for _, e in ipairs(game.all("CrabEnemyC")) do e:SetActorHiddenInGame(true) end
        for _, b in ipairs(game.all("CrabProjectile")) do b:SetActorHiddenInGame(true) end
        for _, c in ipairs(game.all("NiagaraComponent")) do c:SetVisibility(false, true) end
        return true
    end },
}
-- BACK=1: instead, one copy of each effect taken forward to 0.6 s in steps of 0.1 (f_1 to f_6) and then back with negative
-- time (b_5 to b_1), never built up again. b_3 should look like f_3. The effects hang on an actor of our own, whose clock
-- runs backwards (AdvanceSimulation takes no negative time).
if drive.options.BACK then
    local all, stage, TOP = {}, 0, tonumber(drive.options.TOP) or 6
    local function move() for _, c in ipairs(all) do c:AdvanceSimulation(6, 0.1 / 6) end end
    local holder
    steps[#steps + 1] = { "forward and back", function(t)
        if t == 0 then
            local pc = game.controller()
            local cam = pc.PlayerCameraManager
            local l, yaw = cam:GetCameraLocation(), math.rad(cam:GetCameraRotation().Yaw)
            local found = {}
            StaticFindObject("/Script/Niagara.NiagaraComponent"):ForEachProperty(function(p) local n = p:GetFName():ToString() if n:find("Dilation") then found[#found + 1] = n end end)
            drive.log("clocks of an effect: %s", table.concat(found, " "))
            local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = l.X, Y = l.Y, Z = l.Z }, Scale3D = { X = 1, Y = 1, Z = 1 } }
            holder = game.statics():BeginDeferredActorSpawnFromClass(pc, StaticFindObject("/Script/Engine.CameraActor"), transform, 1, pc)
            game.statics():FinishSpawningActor(holder, transform)
            for i, want in ipairs{ "FX_Explosion_Medium", "FX_Explosion_Crystal", "FX_Gib_Small" } do
                for _, s in ipairs(FindAllOf("NiagaraSystem") or {}) do
                    if s:GetFName():ToString() == want then
                        local side = (i - 2) * 900
                        local at = { X = l.X + math.cos(yaw) * 1700 - math.sin(yaw) * side, Y = l.Y + math.sin(yaw) * 1700 + math.cos(yaw) * side, Z = l.Z + 150 }
                        local c = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary"):SpawnSystemAttached(s, holder.RootComponent, FName("None"), at, { Pitch = 0, Yaw = 0, Roll = 0 }, 1, false, true, 0, false)
                        c:SetWorldScale3D({ X = 0.6, Y = 0.6, Z = 0.6 })
                        c:SetForceSolo(true)
                        c:ResetSystem()
                        all[#all + 1] = c
                        break
                    end
                end
            end
        end
        stage = stage + 1
        if stage <= TOP then move() end
        if stage == TOP + 1 then holder.CustomTimeDilation = -0.2 / 0.001 end -- (steps are half a second apart: 0.1 s each)
        if stage <= TOP then shot("f_" .. stage) elseif stage < 2 * TOP then shot("b_" .. 2 * TOP - stage) else return true end
    end, 20 }
end
for _, want in ipairs(drive.options.BACK and {} or { "FX_Explosion_Medium", "FX_Explosion_Crystal", "FX_Gib_Small" }) do
    steps[#steps + 1] = { want, function(t)
        if t == 0 then
            for _, s in ipairs(FindAllOf("NiagaraSystem") or {}) do if s:GetFName():ToString() == want then show(s) break end end
            shot("now_" .. want)
            return
        end
        if t >= 1 and not again then
            again = true
            if drive.options.SAME then for _, s in ipairs(shown) do WAYS[s.way][2](s.c, s.age) end return end
        end
        if again then
            again = false
            shot("later_" .. want)
            return true
        end
    end, 10 }
end
for _, s in ipairs{
    { "leave", function(t) if t < 0.5 then return end player.close() return true end },
    { "back in the lobby", function(t) return t >= 1 and not opened and drive.inLobby() end, 30 },
    { "done", function() return drive.check(true, "tried") or true end },
} do steps[#steps + 1] = s end
drive.run(steps)
