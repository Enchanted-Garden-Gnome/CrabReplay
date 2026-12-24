--[[
    Shows a moment of a replay from the notes in moves.lua, while the replay itself stands still: its enemies, bullets and
    effects are hidden, stand-ins take their places, and the crab is moved. Quick enough for every frame.
    puppets.start(store), puppets.show(note, at) as often as wanted, puppets.stop().

    The stand-ins belong to the player's controller, like the camera, and are gone after stop(). What was hidden is found
    again by its address, never kept: see scout.lua.
--]]
local game = require("game")
local puppets = {}

local HIDE_AGAIN, HIDE_FOR = 0.2, 1 -- after a jump things still appear: hide again this often, for this long (seconds)
local FAR_BELOW = -50000
local GLOW = 10000 -- the world stands still, the glow of a bullet must not

local store              -- nil while nothing is shown
local pools, used = {}, {} -- unused stand-ins by look; used ones by "e" or "b" and the thing's id
local mine = {}          -- the addresses of the stand-ins' effects
local hidden = {}        -- class -> address -> { solid = did it collide } of what start() has hidden
local missing = {}       -- looks whose asset is not there
local since, lastHide = 0, 0

local function load(path)
    if path == "" then return nil end
    local o = StaticFindObject(path)
    if not game.valid(o) then
        pcall(LoadAsset, path:match("^[^.]+"))
        o = StaticFindObject(path)
    end
    return game.valid(o) and o or nil
end

local function spawn(class)
    local pc = game.controller()
    local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = FAR_BELOW }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local a = game.statics():BeginDeferredActorSpawnFromClass(pc, StaticFindObject(class), transform, 1, pc)
    return a, function() game.statics():FinishSpawningActor(a, transform) end
end

local function numbers(text)
    local list = {}
    for x in text:gmatch("%S+") do list[#list + 1] = tonumber(x) or 0 end
    return table.unpack(list)
end

local function dress(mesh, index, line)
    local fields = {}
    for f in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = f end
    local base = load(fields[1])
    if not base then return end
    if #fields == 1 then return mesh:SetMaterial(index, base) end
    local m = mesh:CreateDynamicMaterialInstance(index, base, FName("None"))
    if not game.valid(m) then return end
    for i = 2, #fields - 2, 3 do
        local kind, name, value = fields[i], FName(fields[i + 1]), fields[i + 2]
        if kind == "s" then
            m:SetScalarParameterValue(name, tonumber(value) or 0)
        elseif kind == "v" then
            local r, g, b, a = numbers(value)
            m:SetVectorParameterValue(name, { R = r, G = g, B = b, A = a })
        else
            local texture = load(value)
            if texture then m:SetTextureParameterValue(name, texture) end
        end
    end
end

local make = {}

function make.e(text)
    local lines = {}
    for l in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = l end
    local shape, walk = load(lines[1]), load(lines[2])
    if not shape then return nil end
    local up, yaw, x, y, z = numbers(lines[3])
    local a, finish = spawn("/Script/Engine.SkeletalMeshActor")
    local mesh = a.SkeletalMeshComponent
    mesh:SetMobility(2) -- (movable)
    finish()
    mesh:SetSkeletalMesh(shape, true)
    a:SetActorEnableCollision(false)
    a:SetActorScale3D({ X = x, Y = y, Z = z })
    if walk then
        mesh:PlayAnimation(walk, true)
        mesh.AnimScriptInstance:SetBlendSpaceInput({ X = 0, Y = 1, Z = 0 })
    end
    for i = 4, #lines do dress(mesh, i - 4, lines[i]) end
    return { actor = a, mesh = mesh, up = up, yaw = yaw, walks = walk ~= nil }
end

local function give(effect, name, bytes)
    local field, size = FName(name), #bytes // 4
    if size == 0 then return end
    if name:find("Num") then effect:SetVariableInt(field, (("<i4"):unpack(bytes)))
    elseif name:find("%.Is") then effect:SetVariableBool(field, ("<i4"):unpack(bytes) ~= 0)
    elseif size == 4 and name:find("Tint") then
        local r, g, b, a = ("<ffff"):unpack(bytes)
        effect:SetVariableLinearColor(field, { R = r, G = g, B = b, A = a })
    elseif size >= 3 then
        local x, y, z = ("<fff"):unpack(bytes)
        effect:SetVariableVec3(field, { X = x, Y = y, Z = z })
    else effect:SetVariableFloat(field, (("<f"):unpack(bytes))) end
end

function make.b(text)
    local asset = load(text:match("^[^\n]*"))
    if not asset then return nil end
    local a, finish = spawn("/Script/Niagara.NiagaraActor")
    finish()
    a.CustomTimeDilation = GLOW
    local effect = a.NiagaraComponent
    effect:SetForceSolo(true) -- (or it runs on the world's time)
    effect:SetAllowScalability(false) -- (or the engine drops some when there are many)
    effect:SetAsset(asset, true)
    for name, hex in text:gmatch("\n([^\t\n]*)\t(%x*)") do
        give(effect, name, (hex:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)))
    end
    effect:SetVariableFloat(FName("User.Lifetime"), 1000)
    effect:Activate(true)
    mine[effect:GetAddress()] = true
    return { actor = a, effect = effect }
end

local function setShown(s, shown)
    if not s.effect then return s.actor:SetActorHiddenInGame(not shown) end
    s.effect:SetVisibility(shown, true)
    s.effect:SetPaused(not shown) -- (it would cost as much as a visible one)
end

local function putAway(key)
    local s = used[key]
    used[key] = nil
    setShown(s, false)
    table.insert(pools[s.look], s)
end

-- The stand-in for a thing, or nil if it cannot be shown.
local function standIn(key, look)
    local s = used[key]
    if s then return s end
    if missing[look] then return nil end
    pools[look] = pools[look] or {}
    s = table.remove(pools[look])
    if s then
        setShown(s, true)
    else
        local kind, text = store:lookOf(look)
        s = make[kind] and make[kind](text)
        if not s then missing[look] = true return nil end
        s.look = look
    end
    used[key] = s
    return s
end

-- How each kind of thing in the replay is hidden and shown again. (An actor of ours is none of these classes.)
-- The hidden ones must not collide either: the crab is moved right through them, and each hit would show an effect.
local function setSolid(o, on) if o:GetActorEnableCollision() ~= on then o:SetActorEnableCollision(on) end end
local KINDS = {
    NiagaraComponent = { shown = function(c) return c.bVisible and not mine[c:GetAddress()] end, set = function(c, on) c:SetVisibility(on, true) end },
    CrabProjectile = { shown = function(b) return not b.bHidden end, set = function(b, on, solid)
        b:SetActorHiddenInGame(not on)
        setSolid(b, on and solid)
    end },
    CrabEnemyC = { shown = function(e) return not e.bHidden end, set = function(e, on, solid)
        e:SetActorHiddenInGame(not on)
        setSolid(e, on and solid)
        e.CharacterMovement:SetComponentTickEnabled(on)
    end },
}
local function hideAll()
    lastHide = os.clock()
    for class, kind in pairs(KINDS) do
        hidden[class] = hidden[class] or {}
        for _, o in ipairs(game.all(class)) do
            if kind.shown(o) then
                hidden[class][o:GetAddress()] = { solid = class ~= "NiagaraComponent" and o:GetActorEnableCollision() }
                kind.set(o, false)
            end
        end
    end
end

function puppets.start(notes)
    store, pools, used, mine, hidden, missing = notes, {}, {}, {}, {}, {}
    since = os.clock()
    hideAll()
end

-- (the other calls that move things report what was hit; writing that report down took most of the time)
local place, turned = {}, { Pitch = 0, Roll = 0 }
local function put(s, x, y, z, yaw)
    place.X, place.Y, place.Z, turned.Yaw = x, y, z, yaw
    s.actor:K2_TeleportTo(place, turned)
end

function puppets.show(note, at)
    if os.clock() - since < HIDE_FOR and os.clock() - lastHide > HIDE_AGAIN then hideAll() end
    local crab = game.replayCrab()
    if crab then
        local c = note.crab
        crab.CharacterMovement:SetComponentTickEnabled(false)
        crab:K2_SetActorLocationAndRotation({ X = c.x, Y = c.y, Z = c.z }, { Pitch = 0, Yaw = c.yaw, Roll = 0 }, false, {}, true)
        crab.Mesh:K2_SetRelativeLocation(crab.BaseTranslationOffset, false, {}, true) -- (the game smooths the move away otherwise)
    end
    -- (first the ones not needed any more: the others can use them)
    for key, s in pairs(used) do
        local now = (key:sub(1, 1) == "e" and note.enemies or note.bullets)[tonumber(key:sub(2))]
        if not now or now.look ~= s.look then putAway(key) end
    end
    for id, e in pairs(note.enemies) do
        local s = standIn("e" .. id, e.look)
        if s then
            put(s, e.x, e.y, e.z + s.up, e.yaw + s.yaw)
            if s.walks then s.mesh:SetPosition(at % 1, false) end
        end
    end
    for id, b in pairs(note.bullets) do
        local s = standIn("b" .. id, b.look)
        if s then put(s, b.x, b.y, b.z, 0) end
    end
end

-- How many stand-ins there are: in use, and in all.
function puppets.count()
    local n, all = 0, 0
    for _ in pairs(used) do n = n + 1 end
    for _, pool in pairs(pools) do all = all + #pool end
    return n, n + all
end

-- Takes the stand-ins away and shows the replay's own things again. Call it before a jump.
function puppets.stop()
    if not store then return end
    for _, s in pairs(used) do s.actor:K2_DestroyActor() end
    for _, pool in pairs(pools) do for _, s in ipairs(pool) do s.actor:K2_DestroyActor() end end
    for class, addresses in pairs(hidden) do
        for _, o in ipairs(game.all(class)) do
            local was = addresses[o:GetAddress()]
            if was then KINDS[class].set(o, true, was.solid) end
        end
    end
    local crab = game.replayCrab()
    if crab then crab.CharacterMovement:SetComponentTickEnabled(true) end
    puppets.forget()
end

-- The world is gone, and the stand-ins with it.
function puppets.forget() store, pools, used, mine, hidden, missing = nil, {}, {}, {}, {}, {} end

return puppets
