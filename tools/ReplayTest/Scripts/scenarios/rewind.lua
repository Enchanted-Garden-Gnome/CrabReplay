-- Can a replay be shown backwards, given notes of where everything was? Plays WINDOW seconds of an island forward and
-- notes the places of the crab, enemies and bullets, SAMPLES a second; then freezes the replay and moves everything
-- backwards from the notes. Pictures of both directions, and the time a frame takes. Uses recordings (REUSE).
-- EFFECTS=1: also explosions and beams, by keeping the effects and setting their age. They are looked at every frame, from
-- LEAD seconds before the window. An effect is random: built up again its pieces fly a little differently.
-- Two films: r_ as it was filmed forward, and t_ with the camera turning around the crab.
-- FILM=0.1: only for a film with many pictures (SHOTS=60): the replay's speed while they are taken.
-- LEGS=1: also the walk cycles and attacks, by writing back where each animation was.
local drive, list = require("drive"), require("list")
require("settings").read(nil)
local player, camera, game = require("player"), require("camera"), require("game")
local ISLAND, FROM = tonumber(drive.options.ISLAND) or 81, tonumber(drive.options.FROM) or 22
local WINDOW, SAMPLES, SHOTS = tonumber(drive.options.WINDOW) or 4, 20, tonumber(drive.options.SHOTS) or 10
local LEAD, LEGS = drive.options.EFFECTS and 1.5 or 0, drive.options.LEGS
local FROZEN = 0.001 -- the replay's speed while rewinding
local clip
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do if c.map and c.island == ISLAND then clip = c end end end
if not clip then return drive.finish(false, "no such island") end
local realLength = player.length
local function shot(name) drive.log("SHOT %s", name) game.console("shot showui") end

local notes, spent = {}, 0
-- Effects that stand on their own (explosions, beams): each is kept, with when it began and ended, to set its age later.
local effects, watching = {}, {}
local firstLook, looks, looking = true, 0, 0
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
-- A picked up crystal: from then on, every PULL_STEP seconds, it is told where the crab is and pulled a bit harder.
local PULL, PULL_STEP = 0.1, 0.05
local function pull(c)
    for _, v in ipairs(values(c)) do if v.name == "User.AttractionAlpha" then return (string.unpack("<f", v.raw)) end end
    return 0
end
-- The game uses an effect again and again: each time is noted by itself, with its place.
local function noteEffects(at)
    for _, c in ipairs(game.all("NiagaraComponent")) do
        local key = c:GetAddress()
        local e = watching[key]
        if e == nil then
            local owner = c:GetOwner()
            e = not (game.valid(owner) and owner:IsA("/Script/CrabChampions.CrabProjectile"))
            if e then pcall(function() c:SetAutoDestroy(false) end) end
            watching[key] = e
        end
        if e then
            local active = c:IsActive() and c.bVisible
            local asset = active and game.valid(c.Asset) and c.Asset:GetFullName():match("%S+$")
            if active and (e == true or e.last < at and e.ended) then
                local l, r, z = c:K2_GetComponentLocation(), c:K2_GetComponentRotation(), c:K2_GetComponentScale()
                local owner = c:GetOwner()
                local pickup = game.valid(owner) and owner:GetClass():GetFName():ToString():find("^BP_Pickup_") ~= nil
                local area = game.valid(owner) and owner:IsA("/Script/CrabChampions.CrabDamageArea")
                e = { key = key, pickup = pickup, owner = (pickup or area) and owner:GetAddress() or nil, first = at, last = at, old = firstLook, asset = asset, attached = not c:GetFName():ToString():find("^NiagaraComponent"),
                    place = { X = l.X, Y = l.Y, Z = l.Z }, turned = { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll }, size = { X = z.X, Y = z.Y, Z = z.Z } }
                e.values = values(c)
                if area then -- how long it has burnt, and how long it can
                    e.burnt = owner:GetGameTimeSinceCreation()
                    for _, v in ipairs(e.values) do if v.name == "User.Lifetime" then e.life = (string.unpack("<f", v.raw)) end end
                end
                effects[#effects + 1] = e
                watching[key] = e
            elseif e ~= true then
                if active then e.last = at else e.ended = true end
                if e.pickup and active and not e.picked then
                    local by = pull(c)
                    if by > 0 then e.picked = at - (by - PULL) end
                end
            end
        end
    end
end
-- Legs: each animation keeps where its walk cycles are, in numbers that can be written back.
local cycles = {}
local function players(a)
    local class = a:GetClass()
    local key = class:GetAddress()
    if not cycles[key] then
        cycles[key] = {}
        class:ForEachProperty(function(p)
            local n = p:GetFName():ToString()
            if n:find("SequencePlayer") or n:find("BlendSpacePlayer") then table.insert(cycles[key], n) end
        end)
    end
    return cycles[key]
end
local legTime = 0
local function noteLegs(o, n, at)
    local t = os.clock()
    local a = o.Mesh.AnimScriptInstance
    if game.valid(a) then
        local v = o.CharacterMovement.Velocity
        n.mode = o.CharacterMovement.MovementMode
        n.v, n.t, n.xy, n.rate, n.at = { X = v.X, Y = v.Y, Z = v.Z }, {}, {}, {}, at
        local before = notes[#notes] and notes[#notes].things[o:GetAddress()]
        for i, p in ipairs(players(a)) do
            local node = a[p]
            n.t[i] = node.InternalTimeAccumulator
            local since = before and before.t and before.t[i] and n.t[i] - before.t[i]
            n.rate[i] = since and (since >= 0 and since / math.max(0.001, at - before.at) or before.rate[i]) or 0
            if p:find("BlendSpace") then n.xy[i] = { node.X, node.Y } end
        end
        local m = a:GetCurrentActiveMontage()
        if game.valid(m) then n.montage, n.montageAt = m:GetFullName():match("%S+$"), a:Montage_GetPosition(m) end
    end
    legTime = legTime + os.clock() - t
end
local function cycle(n, i, at) -- where a walk cycle was at a moment after a note
    local t = n.t[i] + n.rate[i] * math.max(0, math.min(0.1, at - n.at))
    return n.xy[i] and t % 1 or t -- (a mix of walks counts from 0 to 1; a single one in seconds, and the game wraps it)
end
local function putLegs(o, n, at)
    local a = o.Mesh.AnimScriptInstance
    if not n.t or not game.valid(a) then return end
    o.CharacterMovement.Velocity = n.v
    if o.CharacterMovement.MovementMode ~= n.mode then o.CharacterMovement:SetMovementMode(n.mode, 0) end -- (in the air or not)
    for i, p in ipairs(players(a)) do a[p].InternalTimeAccumulator = cycle(n, i, at) end
    local m = a:GetCurrentActiveMontage()
    if n.montage then
        local want = StaticFindObject(n.montage)
        if game.valid(want) then
            if not game.valid(m) or m:GetAddress() ~= want:GetAddress() then a:Montage_Play(want, 1, 0, n.montageAt, true) end
            a:Montage_SetPosition(want, n.montageAt)
        end
    elseif game.valid(m) then a:Montage_Stop(0.1, m) end
end
local FEET = { SK_Crab = "sideleg_mid_02_l", SK_Slug = "Body_12", SK_Scorpion = "sideleg_mid_02_l" }
local function feet() -- where a foot of each enemy is, within its body
    local all = {}
    for _, e in ipairs(game.all("CrabEnemyC")) do
        local bone = game.valid(e.Mesh.SkeletalMesh) and FEET[e.Mesh.SkeletalMesh:GetFName():ToString()]
        if bone and not e.bIsEliminated then
            local f = e.Mesh:GetSocketTransform(FName(bone), 2).Translation
            all[e:GetAddress()] = { f.X, f.Y, f.Z }
        end
    end
    return all
end
local footsteps, off, still = {}, {}, {}

local where = {} -- the crab's body in each picture, forward
local function body() local l = game.replayCrab().Mesh:K2_GetComponentLocation() return { l.X, l.Y, l.Z } end
-- What a thing looks like, kept the first time it is seen: a dead one is soon taken away for good.
local looks_, told = {}, false
local function materials(m)
    local all = {}
    for i = 0, m:GetNumMaterials() - 1 do all[i] = m:GetMaterial(i) end
    return all
end
local function look(o, kind)
    local key = o:GetAddress()
    if looks_[key] then return end
    local m = o.Mesh
    local size, l, r = m:K2_GetComponentScale(), m.RelativeLocation, m.RelativeRotation
    local k = { kind = kind, size = { X = size.X, Y = size.Y, Z = size.Z }, materials = materials(m), up = 0, yaw = 0 }
    if kind == "enemy" then
        k.mesh, k.up, k.yaw, k.anims = m.SkeletalMesh, l.Z * o:GetActorScale3D().Z, r.Yaw, {}
        local a = m.AnimScriptInstance
        if game.valid(a) then
            for i, p in ipairs(players(a)) do
                local asset = p:find("BlendSpace") and a[p].BlendSpace or p:find("Sequence") and a[p].Sequence
                if game.valid(asset) then k.anims[i] = asset end
            end
        end
    else k.mesh = m.StaticMesh end
    looks_[key] = k
end
-- What is painted on the ground (the glow of a fire, scorch marks): when each was there.
local decals = {}
local function noteDecals(at)
    for _, d in ipairs(game.all("DecalComponent")) do
        local key, owner = d:GetAddress(), d:GetOwner()
        local there = d.bVisible and not d.bHiddenInGame and d:K2_GetComponentScale().X > 0 and not (game.valid(owner) and owner.bHidden)
        local e = decals[key]
        if there and not e then
            local l = d:K2_GetComponentLocation()
            e = { first = #notes == 0 and -1e9 or at, x = l.X, y = l.Y, z = l.Z, owner = game.valid(owner) and owner:GetClass():GetFName():ToString() or "-" }
            decals[key] = e
        end
        if there then e.last = at end
    end
end
local function note(at)
    local t = os.clock()
    noteDecals(at)
    local s = { at = at, things = {} }
    local function add(o, kind)
        local l, r = o:K2_GetActorLocation(), o:K2_GetActorRotation()
        s.things[o:GetAddress()] = { kind = kind, x = l.X, y = l.Y, z = l.Z, pitch = r.Pitch, yaw = r.Yaw, roll = r.Roll }
        return s.things[o:GetAddress()]
    end
    local crab = game.replayCrab()
    if crab then
        local n = add(crab, "crab")
        if LEGS then noteLegs(crab, n, at) end
    end
    for _, e in ipairs(game.all("CrabEnemyC")) do
        if not e.bHidden and not e.bIsEliminated and not e.Mesh.bHiddenInGame then -- (hidden: still appearing)
            local n = add(e, "enemy")
            n.class = e:GetClass():GetFName():ToString()
            look(e, "enemy")
            if LEGS then noteLegs(e, n, at) end
        end
    end
    for _, d in ipairs(game.all("CrabDestructible")) do
        local m = d.Mesh
        if game.valid(m) and not m.bHiddenInGame and m:K2_GetComponentScale().X > 0 then
            add(d, "destructible").class = d:GetClass():GetFName():ToString()
            look(d, "destructible")
        end
    end
    for _, which in ipairs{ { "pickup", "BP_Pickup_Crystal_C" }, { "pickup", "BP_Pickup_ScavengerHealth_C" }, { "area", "CrabDamageArea" } } do
        local kind, class = table.unpack(which)
        for _, o in ipairs(game.all(class)) do
            if kind == "pickup" and not told then
                told = true
                local up, names = o:GetClass(), {}
                while game.valid(up) do names[#names + 1] = up:GetFName():ToString() up = up:GetSuperStruct() end
                drive.log("a pickup is a %s", table.concat(names, " < "))
            end
            if not o.bHidden and game.valid(o.RootComponent) then add(o, kind).class = o:GetClass():GetFName():ToString() end
        end
    end
    for _, b in ipairs(game.all("CrabProjectile")) do
        if not b.bHidden then
            local n = add(b, "bullet")
            local nc = b.ProjectileNC
            n.asset = game.valid(nc) and game.valid(nc.Asset) and nc.Asset:GetFullName():match("%S+$") or nil
        end
    end
    spent = spent + os.clock() - t
    notes[#notes + 1] = s
end

-- the things at a moment, halfway between two samples where needed
local function between(at)
    local i = 1
    while notes[i + 1] and notes[i + 1].at <= at do i = i + 1 end
    local a, b = notes[i], notes[i + 1] or notes[i]
    return a, b, b.at > a.at and (at - a.at) / (b.at - a.at) or 0
end
local function turn(a, b, k) return a + ((b - a + 180) % 360 - 180) * k end

local real, puppets, shownNow = {}, {}, {}
local function puppet(key, n) -- a copy of an enemy or destructible that has been taken away
    if puppets[key] then return puppets[key] end
    local k = looks_[key]
    if not k or not game.valid(k.mesh) then return end
    local pc, enemy = game.controller(), k.kind == "enemy"
    local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = n.x, Y = n.y, Z = n.z }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local a = game.statics():BeginDeferredActorSpawnFromClass(pc, StaticFindObject("/Script/Engine." .. (enemy and "SkeletalMeshActor" or "StaticMeshActor")), transform, 1, pc)
    local m = enemy and a.SkeletalMeshComponent or a.StaticMeshComponent
    m:SetMobility(2)
    game.statics():FinishSpawningActor(a, transform)
    if enemy then m:SetSkeletalMesh(k.mesh, true) else m:SetStaticMesh(k.mesh) end
    for i, material in pairs(k.materials) do if game.valid(material) then m:SetMaterial(i, material) end end
    a:SetActorEnableCollision(false)
    a:SetActorScale3D(k.size)
    local own
    if enemy and n.t then -- its own walk: the walk cycle that was running, set by hand
        for i in ipairs(n.t) do
            if k.anims[i] and (n.t[i] ~= 0 or #n.t == 1) and not own then m:PlayAnimation(k.anims[i], true) own = i end
        end
    end
    puppets[key] = { actor = a, up = k.up, yaw = k.yaw, own = own, mesh = m }
    return puppets[key]
end

local moved, missing = 0, {}
local effectTime, effectCount = 0, 0
local inUse = {}
local standins = 0
-- Builds an effect up to an age, from nothing.
local function advance(c, by)
    if by < 0.005 then return end
    local n = math.min(40, math.ceil(by / 0.04))
    c:AdvanceSimulation(n, by / n)
end
local function crabAt(at)
    local a, b, k = between(at)
    local key = game.replayCrab():GetAddress()
    local n = a.things[key]
    local m = b.things[key] or n
    return { X = n.x + (m.x - n.x) * k, Y = n.y + (m.y - n.y) * k, Z = n.z + (m.z - n.z) * k }
end
local ALPHA, LOC = FName("User.AttractionAlpha"), FName("User.AttractionLoc")
local built = 0
local function build(e, c, age)
    local still = e.picked and e.picked - e.first or 1e9 -- (how long it lay there)
    if e.pickup and e.built and age < still and age > 2 and e.built < still and e.built > 2 then return end -- (just lying there)
    if e.built and math.abs(e.built - age) < 0.0005 then return end
    e.built, built = age, built + 1
    if e.pickup then c:SetVariableFloat(ALPHA, 0) c:SetVariableVec3(LOC, { X = 0, Y = 0, Z = -50000 }) end
    c:ResetSystem()
    advance(c, math.min(age, still))
    local step = 0
    while e.pickup and still + step * PULL_STEP < age do
        local t = still + step * PULL_STEP
        c:SetVariableFloat(ALPHA, math.min(1, PULL + step * PULL_STEP))
        c:SetVariableVec3(LOC, crabAt(e.first + t))
        advance(c, math.min(PULL_STEP, age - t))
        step = step + 1
    end
end
local function ownPlace(e, a, b, k) -- where the owner of an effect was
    local n = a.things[e.owner]
    if not n then return end
    local m = b.things[e.owner] or n
    return { X = n.x + (m.x - n.x) * k, Y = n.y + (m.y - n.y) * k, Z = n.z + (m.z - n.z) * k }
end
local function putEffects(at, a, b, k)
    local t = os.clock()
    effectCount = 0
    local now = {}
    for _, e in ipairs(effects) do
        if e.component and (e.attached or not e.old) and at >= e.first and at <= e.last + 0.05 and (not e.owner or e.pickup or a.things[e.owner]) and not (e.life and e.burnt + at - e.first > e.life) then now[e.key] = e end
    end
    for key, e in pairs(inUse) do
        if not now[key] then e.component:SetVisibility(false, true) e.component:SetPaused(true) end
    end
    for key, e in pairs(now) do
        local c = e.component
        effectCount = effectCount + 1
        if inUse[key] ~= e then
            c:SetVisibility(true, true)
            if not e.old or e.owner then
                c:SetPaused(false)
                if e.asset and (not game.valid(c.Asset) or c.Asset:GetFullName():match("%S+$") ~= e.asset) then -- (used for something else since)
                    local asset = StaticFindObject(e.asset)
                    if game.valid(asset) then c:SetAsset(asset, true) end
                end
                if not e.attached then
                    c:K2_SetWorldLocationAndRotation(e.place, e.turned, false, {}, true)
                    c:SetWorldScale3D(e.size)
                end
                c:SetAllowScalability(false) -- (the engine leaves out effects when there are many at once)
                c:SetForceSolo(true) -- (run in a batch with others, it ignores its own age)
                e.built = nil
                if e.attached and not e.pickup then
                    c:SetAgeUpdateMode(1)
                    c:SetMaxSimTime(2)
                    c:SetSeekDelta(0.05)
                    c:Activate(true)
                end
            end
        end
        if not e.old or e.owner then
            local age = at - e.first + 0.01
            if e.owner then
                local place = ownPlace(e, a, b, k) or e.place -- (a streak outlives its crystal)
                c:K2_SetWorldLocationAndRotation(place, e.turned, false, {}, true)
                if not e.pickup then age = e.last - at + 0.3 end
            elseif e.attached then age = e.last - at + 0.3 -- (looping ones, such as a glow on an enemy: forward, which costs little)
            else c:K2_SetWorldLocationAndRotation(e.place, e.turned, false, {}, true) end -- (a beam hangs on its weapon, which moves on)
            if e.pickup or not e.attached then build(e, c, age)
            else c:SetDesiredAge(age) end
        end
    end
    inUse = now
    effectTime = os.clock() - t
end
local lastPut
local body0 = {}
local function put(at)
    local a, b, k = between(at)
    local clock = os.clock()
    local ago = at - math.min(0.1, lastPut and clock - lastPut or 0)
    local early = between(ago)
    lastPut = clock
    local now = {}
    moved = 0
    for key, n in pairs(a.things) do
        local m = b.things[key]
        if not m or (m.x - n.x) ^ 2 + (m.y - n.y) ^ 2 + (m.z - n.z) ^ 2 > 1500 ^ 2 then m = n end -- (gone, or another shot)
        local o, up, yaw = real[key], 0, 0
        if o == nil and looks_[key] then
            local p = puppet(key, n)
            if p then
                o, up, yaw = p.actor, p.up, p.yaw
                if p.own and n.t then
                    local xy = n.xy[p.own]
                    if xy then p.mesh.AnimScriptInstance:SetBlendSpaceInput({ X = xy[1], Y = xy[2], Z = 0 }) end
                    p.mesh:SetPosition(cycle(n, p.own, at), false)
                end
            end
        end
        if o then
            now[key] = o
            if shownNow[key] == nil then
                o:SetActorHiddenInGame(false)
                if real[key] and looks_[key] then o.Mesh:SetHiddenInGame(false, false) o.Mesh:Activate(true) o.Mesh:SetComponentTickEnabled(true) end -- (switched off when it died)
            end
            if n.kind == "bullet" and shownNow[key] == nil then
                local nc = o.ProjectileNC
                if n.asset then
                    local asset = StaticFindObject(n.asset)
                    if game.valid(asset) and (not game.valid(nc.Asset) or nc.Asset:GetAddress() ~= asset:GetAddress()) then nc:SetAsset(asset, true) end
                end
                nc:SetVisibility(true, true)
                nc:Activate(true)
                nc:AdvanceSimulation(3, 0.03)
            end
            o:K2_SetActorLocationAndRotation({ X = n.x + (m.x - n.x) * k, Y = n.y + (m.y - n.y) * k, Z = n.z + (m.z - n.z) * k + up },
                { Pitch = turn(n.pitch, m.pitch, k), Yaw = turn(n.yaw, m.yaw, k) + yaw, Roll = turn(n.roll, m.roll, k) }, false, {}, true)
            if body0[key] then o.Mesh:K2_SetRelativeLocation(body0[key], false, {}, true) end -- (a big move can leave the body behind)
            if LEGS and real[key] and n.t then
                local before = early.things[key] -- (the frame itself moves the cycles on by its length)
                putLegs(o, before and before.t and before or n, ago)
            end
            moved = moved + 1
        elseif n.kind ~= "pickup" and n.kind ~= "area" then missing[key] = n.class or n.kind end -- (those two are only an effect: see putEffects)
    end
    for key, o in pairs(shownNow) do if not now[key] then o:SetActorHiddenInGame(true) end end
    shownNow = now
    for _, d in pairs(decals) do
        local there = at >= d.first and at <= d.last + 1 / SAMPLES
        if d.component and there ~= d.shown then d.shown = there d.component:SetVisibility(there, false) end
    end
    if drive.options.EFFECTS then putEffects(at, a, b, k) end
end

local onFrame
LoopInGameThreadWithDelay(1, function()
    if not onFrame then return end
    local ok, err = pcall(onFrame)
    if not ok then onFrame = nil drive.check(false, "a frame of the test", tostring(err)) end
end)
local opened, last = false, 0
local slow, late = false, 0
local function film(letter, turning)
    return function(t)
    if t == 0 then
        local i, wait = last, 0
        local view, yaw0
        if turning then view = game.controller():GetViewTarget() yaw0 = view:K2_GetActorRotation().Yaw camera.stop() end
        local function look()
            local c, yaw = game.replayCrab():K2_GetActorLocation(), yaw0 + 200 * (1 - i / last)
            local y, down = math.rad(yaw), math.rad(-15)
            view:K2_SetActorLocation({ X = c.X - 1000 * math.cos(down) * math.cos(y), Y = c.Y - 1000 * math.cos(down) * math.sin(y), Z = c.Z + 80 - 1000 * math.sin(down) }, false, {}, false)
            view:K2_SetActorRotation({ Pitch = -15, Yaw = yaw, Roll = 0 }, false)
        end
        onFrame = function()
            if wait == 0 then put(i / SHOTS) if turning then look() end wait = 1 return end
            local b, w = body(), where[i] -- (as drawn in the frame before, at the same moment)
            if w then
                local off = math.sqrt((b[1] - w[1]) ^ 2 + (b[2] - w[2]) ^ 2 + (b[3] - w[3]) ^ 2)
                local a = between(i / SHOTS)
                local n = a.things[game.replayCrab():GetAddress()]
                if off > 60 then drive.log("crab off by %.0f at %d: forward %.0f %.0f, now %.0f %.0f, noted %s", off, i, w[1], w[2], b[1], b[2], n and string.format("%.0f %.0f", n.x, n.y) or "nothing") end
            end
            if footsteps[i] and i < last then
                local f = feet()
                for key, w in pairs(footsteps[i]) do
                    local n = f[key]
                    if n and real[key] then off[#off + 1] = math.sqrt((n[1] - w[1]) ^ 2 + (n[2] - w[2]) ^ 2 + (n[3] - w[3]) ^ 2) end
                        local e = footsteps[last][key]
                        if n and real[key] and e then still[#still + 1] = math.sqrt((e[1] - w[1]) ^ 2 + (e[2] - w[2]) ^ 2 + (e[3] - w[3]) ^ 2) end
                end
            end
            put(i / SHOTS)
            if i % math.max(1, last // 12) == 0 then
                local due, dead, names = 0, 0, {}
                for _, e in pairs(inUse) do
                    if not e.attached or e.pickup then
                        due = due + 1
                        if not e.component:IsActive() or not e.component.bVisible or e.component:IsBeingDestroyed() then
                            dead = dead + 1
                            local n = (e.asset or "-"):match("[^.]+$")
                            names[n] = (names[n] or 0) + 1
                        end
                    end
                end
                local list = {} for n, c in pairs(names) do list[#list + 1] = c .. " " .. n end
                drive.log("DUE %s %d: %d effects, %d not alive: %s", letter, i, due, dead, table.concat(list, ", "))
            end
            shot(string.format("%s_%03d", letter, i))
            i, wait = i - 1, 0
            if i < 0 then onFrame = nil end
        end
        return
    end
    return not onFrame
end
end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function() player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() opened = false end }, FROM) return true end },
    { "it plays", function(t) return t > 1 and opened and not player.busy() end, 30 },
    { "forward", function(t)
        if t == 0 then
            game.console("gc.TimeBetweenPurgingPendingKillObjects 3600") -- (the effects of dead enemies are used again; cleaned up, they crash the game)
            player.speed(tonumber(drive.options.SPEED) or 0.1)
            if not drive.options.FOLLOW then camera.toggle() end -- (free: it stays here)
            local begin, picture = player.position() + LEAD, 0
            drive.log("from %.2f s", begin)
            onFrame = function()
                local at = player.position() - begin
                if drive.options.EFFECTS then
                    local b = os.clock()
                    noteEffects(at)
                    firstLook, looks, looking = false, looks + 1, looking + os.clock() - b
                end
                if at < 0 then return end
                if drive.options.FILM and not slow then slow = true player.speed(tonumber(drive.options.FILM)) end
                if #notes == 0 or at >= notes[#notes].at + 1 / SAMPLES then note(at) end
                if at >= picture / SHOTS then
                    late = math.max(late, at - picture / SHOTS)
                    shot(string.format("f_%03d", picture))
                    where[picture] = body()
                    if LEGS then footsteps[picture] = feet() end
                    picture = picture + 1
                end
                if at >= WINDOW then onFrame, last = nil, picture - 1 end
            end
            return
        end
        return not onFrame
    end, 100 },
    { "freeze", function()
        player.speed(FROZEN)
        local most = 0
        for _, s in ipairs(notes) do local n = 0 for _ in pairs(s.things) do n = n + 1 end most = math.max(most, n) end
        drive.log("%d samples, %.1f ms each, at most %d things", #notes, spent / #notes * 1000, most)
        drive.log("pictures at most %.0f ms late", late * 1000)
        if looks > 0 then drive.log("looking at the effects: %.1f ms, %d times", looking / looks * 1000, looks) end
        if LEGS then drive.log("noting the legs: %.1f ms of that", legTime / #notes * 1000) end
        for _, e in ipairs(game.all("CrabC")) do if LEGS then e.Mesh.GlobalAnimRateScale = 1 / FROZEN end end
        local crab = game.replayCrab()
        real[crab:GetAddress()] = crab
        local base = crab.BaseTranslationOffset
        body0[crab:GetAddress()] = { X = base.X, Y = base.Y, Z = base.Z }
        for _, e in ipairs(game.all("CrabEnemyC")) do
            if e.Mesh:K2_GetComponentScale().X > 0 then real[e:GetAddress()] = e end -- (0: taken away for good)
            e.CharacterMovement:SetComponentTickEnabled(false)
            e:SetActorEnableCollision(false)
        end
        for _, d in ipairs(game.all("CrabDestructible")) do
            local m = d.Mesh
            if game.valid(m) and m:K2_GetComponentScale().X > 0 then
                real[d:GetAddress()] = d
                m:SetSimulatePhysics(false)
                d:SetActorEnableCollision(false)
            end
        end
        for _, d in ipairs(game.all("DecalComponent")) do
            local e = decals[d:GetAddress()]
            if e and d:K2_GetComponentScale().X > 0 and not d:IsBeingDestroyed() then e.component = d
            elseif not e then d:SetVisibility(false, false) end
        end
        local painted = {}
        for _, d in pairs(decals) do
            local n = painted[d.owner] or { 0, 0, 0 }
            painted[d.owner] = n
            n[1], n[2], n[3] = n[1] + 1, n[2] + (d.first >= 0 and 1 or 0), n[3] + (d.component and 0 or 1)
        end
        for owner, n in pairs(painted) do drive.log("painted on the ground: %d of %s, %d of them new, %d gone by the end", n[1], owner, n[2], n[3]) end
        for _, o in ipairs(game.all("CrabDamageArea")) do -- (its glow on the ground is not part of its effect)
            if game.valid(o.RootComponent) and o.RootComponent:K2_GetComponentScale().X > 0 then
                real[o:GetAddress()] = o
                if not notes[#notes].things[o:GetAddress()] then o:SetActorHiddenInGame(true) end
            end
        end
        if drive.options.EFFECTS then
            local by, found, ended, thrown = {}, 0, 0, {}
            for _, c in ipairs(game.all("NiagaraComponent")) do by[c:GetAddress()] = c end
            for _, e in ipairs(effects) do
                e.component = by[e.key]
                -- a picked up crystal, or a burnt out area: its effect went with it, so a new one of the same kind
                local lost = e.component and (e.component:IsBeingDestroyed() or e.component:K2_GetComponentScale().X == 0)
                if lost then
                    local n = (e.asset or "-"):match("[^.]+$") .. (e.attached and " (part of something)" or "")
                    thrown[n] = (thrown[n] or 0) + 1
                end
                if lost and e.asset and (e.owner or not e.attached) then
                    local asset = StaticFindObject(e.asset)
                    if game.valid(asset) then
                        e.component = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary"):SpawnSystemAtLocation(game.controller(), asset, e.place, e.turned, e.size, false, true, 0, false)
                        give(e.component, e.values)
                        e.component:SetVisibility(false, true)
                        e.key = -#effects - standins -- (its own, not that of what is gone)
                        standins = standins + 1
                    end
                end
                if e.component and not inUse[e.key] then inUse[e.key] = { component = e.component } end -- (to be hidden, or set up when first needed)
                if e.component then found = found + 1 end
            end
            for n, c in pairs(thrown) do drive.log("thrown away by the game: %d %s", c, n) end
            drive.log("%d effects noted, %d still there, %d made anew", #effects, found, standins)
            local by2, names = {}, {}
            for _, e in ipairs(effects) do
                local n = (e.asset or "-"):match("[^.]+$") .. (e.attached and " (part of something)" or "")
                if not by2[n] then by2[n] = { 0, 0 } names[#names + 1] = n end
                by2[n][1], by2[n][2] = by2[n][1] + 1, by2[n][2] + e.last - e.first
            end
            table.sort(names, function(a, b) return by2[a][1] > by2[b][1] end)
            local picked, after = 0, 0
            for _, e in ipairs(effects) do if e.picked then picked, after = picked + 1, after + e.last - e.picked end end
            drive.log("%d picked up, seen for %.2f s after that", picked, after / math.max(1, picked))
            for i = 1, math.min(14, #names) do drive.log("  %d x %s, %.2f s each", by2[names[i]][1], names[i], by2[names[i]][2] / by2[names[i]][1]) end
        end
        crab.CharacterMovement:SetComponentTickEnabled(false)
        for _, b in ipairs(game.all("CrabProjectile")) do real[b:GetAddress()] = b b:SetActorEnableCollision(false) end
        for key, n in pairs(notes[#notes].things) do if real[key] then shownNow[key] = real[key] end end
        local kinds, gone = {}, {}
        for _, s in ipairs(notes) do for key, n in pairs(s.things) do
            if not kinds[key] then kinds[key] = true if not real[key] then gone[n.class or n.kind] = (gone[n.class or n.kind] or 0) + 1 end end
        end end
        for what, n in pairs(gone) do drive.log("gone by the end: %d %s", n, what) end
        return true
    end },
    { "backward, filmed", film("r", false), 150 },
    { "backward and forward in real time", function(t)
        if drive.options.FILM then return true end
        if t == 0 then
            put(WINDOW)
            local start, frames, work, most, before, worst = os.clock(), 0, 0, 0, os.clock(), 0
            onFrame = function()
                local now = os.clock()
                worst, before = math.max(worst, now - before), now
                local at = now - start
                put(at < WINDOW and WINDOW - at or at - WINDOW)
                local took = os.clock() - now
                frames, work, most = frames + 1, work + took, math.max(most, took)
                if at >= 2 * WINDOW then
                    onFrame = nil
                    drive.log("effects: %d, %d built up in all, %.1f ms", effectCount, built, effectTime * 1000) drive.log("REAL TIME: %.0f frames a second, moving takes %.1f ms, at most %.1f; worst frame %.0f ms; %d things at the end", frames / at, work / frames * 1000, most * 1000, worst * 1000, moved)
                end
            end
            return
        end
        return not onFrame
    end, 40 },
    { "let the effects catch up", function(t) put(last / SHOTS) return t >= 2 end },
    { "backward, the camera turning", film("t", true), 150 },
    { "how it was without", function(t)
        if t == 0 then
            local start, frames = os.clock(), 0
            onFrame = function() frames = frames + 1 if os.clock() - start >= 2 then onFrame = nil drive.log("standing still: %.0f frames a second", frames / 2) end end
            return
        end
        return not onFrame
    end },
    { "leave", function()
        local n = {} for _, kind in pairs(missing) do n[kind] = (n[kind] or 0) + 1 end
        for kind, c in pairs(n) do drive.log("never shown: %d %s", c, kind) end
        drive.check(next(n) == nil, "nothing is missing in the rewind")
        for what, all in pairs{ ["feet written back"] = off, ["feet if the legs stood still"] = still } do
            table.sort(all)
            if #all > 0 then drive.log("%s: half are off by under %.1f, 9 in 10 by under %.1f (%d looks)", what, all[math.ceil(#all / 2)], all[math.ceil(#all * .9)], #all) end
        end
        player.close()
        return true
    end },
    { "back in the lobby", function(t) if t >= 1 and not opened and drive.inLobby() then
        game.console("gc.TimeBetweenPurgingPendingKillObjects 61.1")
        return true
    end end, 30 },
    { "done", function() return drive.check(true, "tried") or true end },
}
