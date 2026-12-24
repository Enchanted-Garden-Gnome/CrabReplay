--[[
    Notes where everything is while a replay is watched (see moves.lua). What an enemy or a bullet looks like is written
    down as names and values, never kept as an object of the game: a jump frees those, and using them crashes the game.

    An enemy's look:  mesh, walk, "up yaw sizeX sizeY sizeZ", then one line for each of its materials
    A bullet's look:  its effect, then one line for each value the game gave the effect
--]]
local game = require("game")
local scout = {}

local round = 0        -- counts the notes
local seen = {}        -- address -> { id, look, round, is = the address of its mesh or effect }
local defaults = {}    -- address -> is it only the class's default object? (finding out is slow)
local lastId = 0
local effects, effectsOf = {}, nil -- effect's name -> look, for one store

-- Everything is somewhere else now: after a jump, or on another island.
function scout.forget() seen, defaults = {}, {} end

local function all(class)
    local list = {}
    for _, o in ipairs(FindAllOf(class) or {}) do
        if game.valid(o) then
            local address = o:GetAddress()
            if defaults[address] == nil then defaults[address] = o:GetFullName():find("Default__", 1, true) ~= nil end
            if not defaults[address] then list[#list + 1] = { o = o, address = address } end
        end
    end
    return list
end

-- The path to find an asset again; nil for things that are not assets.
local function path(o)
    local name = game.valid(o) and o:GetFullName():match("%s(.+)$")
    return name and name:find("^/") and not name:find("^/Engine/Transient") and not name:find(":", 1, true) and name or nil
end

local function number(x) return string.format("%.3g", x) end

-- A material: its asset, and the values the game changed: kind, name, value, kind, name, value, ...
local function material(m)
    local fields = {}
    if game.valid(m) and m:IsA("/Script/Engine.MaterialInstanceDynamic") then
        m.ScalarParameterValues:ForEach(function(_, v)
            v = v:get()
            table.move({ "s", v.ParameterInfo.Name:ToString(), number(v.ParameterValue) }, 1, 3, #fields + 1, fields)
        end)
        m.VectorParameterValues:ForEach(function(_, v)
            v = v:get()
            local c = v.ParameterValue
            table.move({ "v", v.ParameterInfo.Name:ToString(), table.concat({ number(c.R), number(c.G), number(c.B), number(c.A) }, " ") },
                1, 3, #fields + 1, fields)
        end)
        m.TextureParameterValues:ForEach(function(_, v)
            v = v:get()
            local texture = path(v.ParameterValue)
            if texture then table.move({ "t", v.ParameterInfo.Name:ToString(), texture }, 1, 3, #fields + 1, fields) end
        end)
        m = m.Parent
    end
    return table.concat({ path(m) or "", table.unpack(fields) }, "\t")
end

local function enemyLook(e)
    local m = e.Mesh
    local mesh = path(m.SkeletalMesh)
    if not mesh then return nil end
    local walk
    local a = m.AnimScriptInstance
    if game.valid(a) then
        a:GetClass():ForEachProperty(function(p)
            local name = p:GetFName():ToString()
            if not walk and name:find("BlendSpacePlayer", 1, true) then walk = path(a[name].BlendSpace) end
        end)
    end
    -- (not the mesh's own place: the game shifts that a little all the time, and each would be another look)
    local up, r, size = e.BaseTranslationOffset.Z, m.RelativeRotation, m:K2_GetComponentScale()
    local lines = { mesh, walk or "", string.format("%.3g %.0f %.3g %.3g %.3g", up * e:GetActorScale3D().Z, r.Yaw, size.X, size.Y, size.Z) }
    for i = 0, m:GetNumMaterials() - 1 do lines[#lines + 1] = material(m:GetMaterial(i)) end
    return table.concat(lines, "\n")
end

-- The values the game gave an effect (colour, size, ...), from the bytes the engine keeps them in: name, bytes as hex.
local function bulletLook(effect, name)
    local store, bytes, values = effect.OverrideParameters, {}, {}
    store.ParameterData:ForEach(function(i, b) bytes[i] = b:get() end)
    store.SortedParameterOffsets:ForEach(function(_, v)
        v = v:get()
        values[#values + 1] = { name = v.Name:ToString(), at = v.Offset }
    end)
    table.sort(values, function(a, b) return a.at < b.at end)
    local lines = { name }
    for i, v in ipairs(values) do
        local hex = {}
        for k = v.at + 1, math.min(v.at + 16, values[i + 1] and values[i + 1].at or #bytes, #bytes) do hex[#hex + 1] = string.format("%02x", bytes[k]) end
        lines[#lines + 1] = v.name .. "\t" .. table.concat(hex)
    end
    return table.concat(lines, "\n")
end

local function useStore(store)
    if effectsOf == store then return end
    effects, effectsOf, seen = {}, store, {}
    for i = 1, #store.looks do
        local kind, text = store:lookOf(i)
        if kind == "b" then effects[text:match("^[^\n]*")] = i end
    end
end

-- The entry for a thing seen now; a thing that was away, or changed what it is, counts as another one.
local function entry(address, is, look)
    local s = seen[address]
    if not s or s.round ~= round - 1 or s.is ~= is then
        lastId = lastId % 65535 + 1
        s = { id = lastId, is = is, look = look() }
        seen[address] = s
    end
    s.round = round
    return s.look and s
end

-- A note of this moment, or nil while there is no crab.
function scout.note(store)
    local crab = game.replayCrab()
    if not crab then return nil end
    useStore(store)
    round = round + 1
    local l = crab:K2_GetActorLocation()
    local note = { crab = { x = l.X, y = l.Y, z = l.Z, yaw = crab:K2_GetActorRotation().Yaw }, enemies = {}, bullets = {} }
    for _, found in ipairs(all("CrabEnemyC")) do
        local e = found.o
        if not e.bHidden and not e.bIsEliminated then
            local s = entry(found.address, 0, function()
                local text = enemyLook(e)
                return text and store:look("e", text)
            end)
            if s then
                l = e:K2_GetActorLocation()
                note.enemies[#note.enemies + 1] = { id = s.id, look = s.look, x = l.X, y = l.Y, z = l.Z, yaw = e:K2_GetActorRotation().Yaw }
            end
        end
    end
    for _, found in ipairs(all("CrabProjectile")) do
        local b = found.o
        if not b.bHidden then
            local effect = b.ProjectileNC
            local asset = game.valid(effect) and effect.Asset
            if game.valid(asset) then
                local s = entry(found.address, asset:GetAddress(), function()
                    local name = path(asset)
                    if name and not effects[name] then effects[name] = store:look("b", bulletLook(effect, name)) end
                    return effects[name]
                end)
                if s then
                    l = b:K2_GetActorLocation()
                    note.bullets[#note.bullets + 1] = { id = s.id, look = s.look, x = l.X, y = l.Y, z = l.Z }
                end
            end
        end
    end
    return note
end

return scout
