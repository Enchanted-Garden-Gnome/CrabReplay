-- Can an island be gone through quickly, noting where everything is, so that dragging on the timeline can show it?
-- Goes through ISLAND once at normal speed for WINDOW seconds from FROM (what is right), then as a whole at each of
-- SPEEDS, and compares: how long it takes, and how far off the crab, enemies and bullets are. Uses recordings (REUSE).
-- DRAG=1: then drags along the timeline with stand-ins moved from the notes of the last pass: how many frames a second,
-- and SHOTS=60: a film of it (d_). Then lets go with a normal jump.
local drive, list = require("drive"), require("list")
require("settings").read(nil)
local player, camera, game = require("player"), require("camera"), require("game")
local ISLAND, FROM, WINDOW = tonumber(drive.options.ISLAND) or 18, tonumber(drive.options.FROM) or 10, tonumber(drive.options.WINDOW) or 8
local SAMPLES = tonumber(drive.options.SAMPLES) or 10 -- a second, of the replay
local SPEEDS = {}
for x in (drive.options.SPEEDS or "4,8"):gmatch("[%d.]+") do SPEEDS[#SPEEDS + 1] = tonumber(x) end
local clip
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do if c.map and c.island == ISLAND then clip = c end end end
if not clip then return drive.finish(false, "no such island") end
local LENGTH = clip.length
player.length = function() return LENGTH + 1000 end -- (it must not go on to the next clip)

local function place(o) local l = o:K2_GetActorLocation() return { x = l.X, y = l.Y, z = l.Z } end
-- The values the game gave an effect (colour, size, how many crystals), from the bytes the engine keeps them in.
local function values(c)
    local store, bytes, all = c.OverrideParameters, {}, {}
    store.ParameterData:ForEach(function(i, b) bytes[i] = b:get() end)
    store.SortedParameterOffsets:ForEach(function(_, v)
        local var = v:get()
        all[#all + 1] = { name = var.Name:ToString(), at = var.Offset }
    end)
    table.sort(all, function(a, b) return a.at < b.at end)
    for i, v in ipairs(all) do
        local size = math.min(16, (all[i + 1] and all[i + 1].at or #bytes) - v.at) // 4
        local raw = {}
        for k = v.at + 1, v.at + size * 4 do raw[#raw + 1] = string.char(bytes[k]) end
        v.size, v.raw = size, table.concat(raw)
    end
    return all
end
local function give(c, all)
    for _, v in ipairs(all) do
        local f = FName(v.name)
        if v.name:find("Num") then c:SetVariableInt(f, (string.unpack("<i4", v.raw)))
        elseif v.name:find("%.Is") then c:SetVariableBool(f, string.unpack("<i4", v.raw) ~= 0)
        elseif v.name:find("Tint") and v.size == 4 then
            local x, y, z, w = string.unpack("<ffff", v.raw)
            c:SetVariableLinearColor(f, { R = x, G = y, B = z, A = w })
        elseif v.size >= 3 then
            local x, y, z = string.unpack("<fff", v.raw)
            c:SetVariableVec3(f, { X = x, Y = y, Z = z })
        else c:SetVariableFloat(f, (string.unpack("<f", v.raw))) end
    end
end
-- What enemies and bullets look like, by class; needed once the real ones are gone.
local looks, sizes, colours, given = {}, {}, {}, {}
local function materials(m)
    local all = {}
    for i = 0, m:GetNumMaterials() - 1 do all[i] = m:GetMaterial(i) end
    return all
end
local function look(e, class)
    local m = e.Mesh
    local l, r = m.RelativeLocation, m.RelativeRotation
    local k = { mesh = m.SkeletalMesh, up = l.Z * e:GetActorScale3D().Z, yaw = r.Yaw }
    if not game.valid(k.mesh) then return end
    local a = m.AnimScriptInstance
    if game.valid(a) then
        a:GetClass():ForEachProperty(function(p)
            local n = p:GetFName():ToString()
            if not k.walk and n:find("BlendSpacePlayer") and game.valid(a[n].BlendSpace) then k.walk = a[n].BlendSpace end
        end)
    end
    looks[class] = k
end
local function note(at)
    local s = { at = at, enemies = {}, bullets = {}, count = 0, shots = 0 }
    local crab = game.replayCrab()
    if crab then s.crab = place(crab) s.crab.yaw = crab:K2_GetActorRotation().Yaw end
    for _, e in ipairs(game.all("CrabEnemyC")) do
        if not e.bHidden and not e.bIsEliminated then
            local n = place(e)
            n.class = e:GetClass():GetFName():ToString()
            n.yaw = e:K2_GetActorRotation().Yaw
            if not looks[n.class] then look(e, n.class) end
            if not sizes[e:GetAddress()] then local z = e.Mesh:K2_GetComponentScale() sizes[e:GetAddress()] = { X = z.X, Y = z.Y, Z = z.Z } colours[e:GetAddress()] = materials(e.Mesh) end
            s.enemies[e:GetAddress()], s.count = n, s.count + 1
        end
    end
    for _, b in ipairs(game.all("CrabProjectile")) do
        if not b.bHidden then
            local n, nc = place(b), b.ProjectileNC
            local asset = game.valid(nc) and nc.Asset
            n.asset = game.valid(asset) and asset:GetFullName():match("%S+$") or nil
            if n.asset and not given[n.asset] then given[n.asset] = values(nc) end
            s.bullets[b:GetAddress()], s.shots = n, s.shots + 1
        end
    end
    return s
end

local onFrame, opened, truth, scanned = nil, false, nil, nil
LoopInGameThreadWithDelay(1, function()
    if not onFrame then return end
    local ok, err = pcall(onFrame)
    if not ok then onFrame = nil drive.check(false, "a frame of the test", tostring(err)) end
end)

local function far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
local function mix(a, b, k)
    if not b or far(a, b) > 1500 then return a end
    return { x = a.x + (b.x - a.x) * k, y = a.y + (b.y - a.y) * k, z = a.z + (b.z - a.z) * k }
end
local function spread(all)
    if #all == 0 then return "none" end
    table.sort(all)
    return string.format("half under %.0f, 9 in 10 under %.0f, at most %.0f", all[math.ceil(#all / 2)], all[math.ceil(#all * .9)], all[#all])
end
local function around(notes, at) -- the notes before and after a moment
    local low, high = 1, #notes
    while low < high do
        local m = (low + high + 1) // 2
        if notes[m].at <= at then low = m else high = m - 1 end
    end
    local a, b = notes[low], notes[low + 1] or notes[low]
    return a, b, b.at > a.at and math.max(0, (at - a.at) / (b.at - a.at)) or 0
end
local function crabOff(notes, shift)
    local all = {}
    for _, s in ipairs(truth) do
        local a, b, k = around(notes, s.at + shift)
        if s.crab and a.crab then all[#all + 1] = far(s.crab, mix(a.crab, b.crab, k)) end
    end
    return all
end
local function compare(notes)
    local best, least = 0, nil -- (its clock can run early or late: the shift at which the crab fits)
    for i = -150, 150 do
        local all = crabOff(notes, i / 100)
        local sum = 0 for _, d in ipairs(all) do sum = sum + math.min(d, 1000) end
        if not least or sum < least then least, best = sum, i / 100 end
    end
    drive.log("    the crab is off: %s", spread(crabOff(notes, 0)))
    drive.log("    with its clock put right by %.2f s: %s", best, spread(crabOff(notes, best)))
    local enemies, right, near, shots, shotsNear, lost = {}, 0, 0, 0, 0, {}
    for _, s in ipairs(truth) do
        local a, b, k = around(notes, s.at + best)
        for _, e in pairs(s.enemies) do -- (another pass, other objects: the nearest one of its kind)
            local least
            for key, n in pairs(a.enemies) do if n.class == e.class then
                local d = far(e, mix(n, b.enemies[key], k))
                if not least or d < least then least = d end
            end end
            right = right + 1
            if least then enemies[#enemies + 1] = least end
            if least and least < 200 then near = near + 1 else lost[e.class] = (lost[e.class] or 0) + 1 end
        end
        for _, e in pairs(s.bullets) do
            shots = shots + 1
            for key, n in pairs(a.bullets) do if far(e, mix(n, b.bullets[key], k)) < 300 then shotsNear = shotsNear + 1 break end end
        end
    end
    drive.log("    enemies are off: %s; %.0f %% within 200", spread(enemies), near / math.max(1, right) * 100)
    for class, n in pairs(lost) do if n > right / 50 then drive.log("      further off: %d x %s", n, class) end end
    drive.log("    bullets: %.0f %% have one within 300", shotsNear / math.max(1, shots) * 100)
end

-- One pass from `from` to `to` at `speed`; done(notes) at the end.
local function pass(speed, from, to, done)
    local stage, began, begun = "jump", os.clock(), nil
    return function(t)
        if t == 0 then player.pause(false) player.speed(1) player.jump(from) return end
        if stage == "jump" then
            if player.busy() then return end
            stage, began = "run", os.clock()
            local notes, spent, frames, gap = {}, 0, 0, 0
            looks, sizes, colours, given = {}, {}, {}, {} -- (the jump has freed what the pass before saw)
            local start = player.position()
            player.speed(speed)
            local taken = 0
            local fresh -- the note of the frame before
            onFrame = function()
                local at = player.position()
                -- (the replay moves everything before the clock goes on: what was seen belongs to the next frame's time)
                if fresh then fresh.at, fresh = at, nil end
                frames = frames + 1
                local last = notes[#notes]
                if not last or at >= taken + 1 / SAMPLES then
                    taken = at
                    if last then gap = math.max(gap, at - last.at) end
                    local c = os.clock()
                    fresh = note(at)
                    notes[#notes + 1] = fresh
                    spent = spent + os.clock() - c
                end
                if at < to then return end
                onFrame = nil
                player.speed(0.1)
                local took = os.clock() - began
                drive.log("%gx: %.1f s of island in %.1f s (%.1f times as fast), %.0f frames a second", speed, at - start, took, (at - start) / took, frames / took)
                drive.log("    %d notes, %.1f ms each, %.1f s in all; %.1f a second, longest gap %.2f s", #notes, spent / #notes * 1000, spent, #notes / (at - start), gap)
                done(notes)
                scanned = notes
                stage = "done"
            end
        end
        return stage == "done" or not onFrame
    end
end

-- Dragging: the replay stands still, and stand-ins are moved to where the notes say.
local pools, used, made, moved = {}, {}, 0, 0
local function newEnemy(class)
    local pc, k = game.controller(), looks[class]
    local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = -50000 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local a = game.statics():BeginDeferredActorSpawnFromClass(pc, StaticFindObject("/Script/Engine.SkeletalMeshActor"), transform, 1, pc)
    local m = a.SkeletalMeshComponent
    m:SetMobility(2)
    game.statics():FinishSpawningActor(a, transform)
    m:SetSkeletalMesh(k.mesh, true)
    a:SetActorEnableCollision(false)
    if game.valid(k.walk) then m:PlayAnimation(k.walk, true) m.AnimScriptInstance:SetBlendSpaceInput({ X = 0, Y = 1, Z = 0 }) end
    return { actor = a, mesh = m, up = k.up, yaw = k.yaw, walk = game.valid(k.walk) }
end
local function newBullet(asset)
    local o = StaticFindObject(asset)
    if not game.valid(o) then return end
    local pc = game.controller()
    local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = -50000 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local a = game.statics():BeginDeferredActorSpawnFromClass(pc, StaticFindObject("/Script/Niagara.NiagaraActor"), transform, 1, pc)
    game.statics():FinishSpawningActor(a, transform)
    a.CustomTimeDilation = 1000 -- (the world stands still, its glow should not)
    local c = a.NiagaraComponent
    c:SetForceSolo(true) -- (or it runs on the world's time)
    c:SetAllowScalability(false)
    c:SetAsset(o, true)
    give(c, given[asset])
    c:SetVariableFloat(FName("User.Lifetime"), 1000)
    c:Activate(true)
    return { effect = c }
end
local function show(s, on) if s.effect then s.effect:SetVisibility(on, true) else s.actor:SetActorHiddenInGame(not on) end end
local function standin(key, kind, make)
    local s = used[key]
    if s and s.kind == kind then return s end
    if s then show(s, false) table.insert(pools[s.kind], s) end
    pools[kind] = pools[kind] or {}
    s = table.remove(pools[kind])
    if s then show(s, true) else s = make(kind) if not s then return end s.kind = kind made = made + 1 end
    used[key] = s
    return s
end
local function turn(a, b, k) return a + ((b - a + 180) % 360 - 180) * k end
local function putAll(at)
    local a, b, k = around(scanned, at)
    k = math.min(1, k)
    moved = 0
    local crab, now = game.replayCrab(), {}
    if crab and a.crab then
        local p = mix(a.crab, b.crab, k)
        crab:K2_SetActorLocationAndRotation({ X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = turn(a.crab.yaw, b.crab and b.crab.yaw or a.crab.yaw, k), Roll = 0 }, false, {}, true)
        crab.Mesh:K2_SetRelativeLocation(crab.BaseTranslationOffset, false, {}, true)
    end
    for key, n in pairs(a.enemies) do
        local s = looks[n.class] and standin(key, n.class, newEnemy)
        if s then
            local m, p = b.enemies[key], mix(n, b.enemies[key], k)
            s.actor:K2_SetActorLocationAndRotation({ X = p.x, Y = p.y, Z = p.z + s.up }, { Pitch = 0, Yaw = turn(n.yaw, m and m.yaw or n.yaw, k) + s.yaw, Roll = 0 }, false, {}, true)
            if s.size ~= key then s.size = key s.actor:SetActorScale3D(sizes[key])
                for i, material in pairs(colours[key]) do if game.valid(material) then s.mesh:SetMaterial(i, material) end end -- (each enemy has its own)
            end
            if s.walk then s.mesh:SetPosition(at % 1, false) end
            now[key], moved = true, moved + 1
        end
    end
    for key, n in pairs(a.bullets) do
        local s = n.asset and standin(key, n.asset, newBullet)
        if s then
            local p = mix(n, b.bullets[key], k)
            s.effect:K2_SetWorldLocation({ X = p.x, Y = p.y, Z = p.z }, false, {}, true)
            now[key], moved = true, moved + 1
        end
    end
    for key, s in pairs(used) do if not now[key] then show(s, false) table.insert(pools[s.kind], s) used[key] = nil end end
end
local SHOTS, DRAG = tonumber(drive.options.SHOTS), 4 -- (seconds the drag takes)
local function hand(t) -- where the mouse is on the timeline: 8 s forward, and most of it back
    local function ease(x) return x * x * (3 - 2 * x) end
    if t < DRAG / 2 then return FROM + 8 * ease(t / (DRAG / 2)) end
    return FROM + 8 - 6 * ease(math.min(1, t / (DRAG / 2) - 1))
end

local stages = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function()
        game.console("gc.TimeBetweenPurgingPendingKillObjects 3600") -- (the colours of dead enemies are used again)
        drive.log("island %d is %.1f s long", ISLAND, LENGTH)
        player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() opened = false end })
        return true
    end },
    { "it plays", function(t) return t > 1 and opened and not player.busy() end, 30 },
    { "at normal speed", pass(1, FROM, math.min(FROM + WINDOW, LENGTH - 1), function(notes) truth = notes end), 60 },
}
stages[#stages + 1] = { "again", pass(1, FROM, math.min(FROM + WINDOW, LENGTH - 1), compare), 60 }
for _, speed in ipairs(SPEEDS) do
    stages[#stages + 1] = { "at " .. speed .. "x", pass(speed, 0, LENGTH - 1, compare), 60 }
end
if drive.options.DRAG then
    stages[#stages + 1] = { "stand still", function(t)
        if t == 0 then
            player.speed(0.001)
            for _, c in ipairs(game.all("NiagaraComponent")) do c:SetVisibility(false, true) end
            for _, e in ipairs(game.all("CrabEnemyC")) do e:SetActorHiddenInGame(true) e:SetActorEnableCollision(false) e.CharacterMovement:SetComponentTickEnabled(false) end
            for _, b in ipairs(game.all("CrabProjectile")) do b:SetActorHiddenInGame(true) b:SetActorEnableCollision(false) end
            game.replayCrab().CharacterMovement:SetComponentTickEnabled(false)
            putAll(FROM)
        end
        return t >= 1
    end }
    stages[#stages + 1] = { "drag", function(t)
        if t == 0 then
            local start, frames, work, most, before, worst = os.clock(), 0, 0, 0, os.clock(), 0
            onFrame = function()
                local now = os.clock()
                worst, before = math.max(worst, now - before), now
                putAll(hand(now - start))
                local took = os.clock() - now
                frames, work, most = frames + 1, work + took, math.max(most, took)
                if now - start >= DRAG then
                    onFrame = nil
                    drive.log("DRAGGING: %.0f frames a second, moving takes %.1f ms, at most %.1f; worst frame %.0f ms; %d stand-ins made, %d things at the end", frames / DRAG, work / frames * 1000, most * 1000, worst * 1000, made, moved)
                end
            end
            return
        end
        return not onFrame
    end, 30 }
    if SHOTS then stages[#stages + 1] = { "film", function(t)
        if t == 0 then
            local i, wait = 0, false
            onFrame = function()
                putAll(hand(i / SHOTS))
                wait = not wait
                if wait then return end
                drive.log("SHOT d_%03d", i)
                game.console("shot showui")
                i = i + 1
                if i > DRAG * SHOTS then onFrame = nil end
            end
            return
        end
        return not onFrame
    end, 120 } end
    stages[#stages + 1] = { "let go", function(t)
        if t == 0 then
            for key, s in pairs(used) do show(s, false) end
            player.speed(1)
            player.jump(hand(DRAG))
            return
        end
        return not player.busy() and drive.check(t < 10, "a normal jump after dragging", string.format("%.1f s", t)) or false
    end, 30 }
    stages[#stages + 1] = { "it goes on", function(t)
        if t < 1.5 then return end
        local crab, n = game.replayCrab(), note(player.position())
        local a, b, k = around(scanned, player.position())
        drive.log("after letting go: the crab is %.0f from its note, %d enemies (noted %d), %d bullets (noted %d)", far(n.crab, mix(a.crab, b.crab, k)), n.count, a.count, n.shots, a.shots)
        drive.log("SHOT after") game.console("shot showui")
        return true
    end }
end
for _, s in ipairs{
    { "leave", function() player.close() return true end },
    { "back in the lobby", function(t) return t >= 1 and not opened and drive.inLobby() end, 30 },
    { "done", function() game.console("gc.TimeBetweenPurgingPendingKillObjects 61.1") return drive.check(true, "measured") or true end },
} do stages[#stages + 1] = s end
drive.run(stages)
