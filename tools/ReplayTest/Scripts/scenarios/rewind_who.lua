-- For a rewind: what in the world appears, vanishes, hides or moves in WINDOW seconds of an island? Lists it by class,
-- with what each is made of. Uses recordings (REUSE).
local drive, list = require("drive"), require("list")
require("settings").read(nil)
local player, camera, game = require("player"), require("camera"), require("game")
local ISLAND, FROM, WINDOW = tonumber(drive.options.ISLAND) or 18, tonumber(drive.options.FROM) or 10, tonumber(drive.options.WINDOW) or 4
local clip
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do if c.map and c.island == ISLAND then clip = c end end end
if not clip then return drive.finish(false, "no such island") end
local function name(o) return game.valid(o) and o:GetFName():ToString() or "-" end
local function try(f) local ok, r = pcall(f) if ok then return r end return "ERR " .. tostring(r):sub(1, 40) end
local class_done = {}
local seen, classes, order, opened, looks, spent = {}, {}, {}, false, 0, 0

-- what an actor is made of, and its state
local function parts(o)
    local out = {}
    local ok, err = pcall(function()
        o:GetClass():ForEachProperty(function() end)
        local class = o:GetClass()
        while game.valid(class) and name(class) ~= "Actor" do
            class:ForEachProperty(function(p)
                local n = p:GetFName():ToString()
                local v = try(function() return o[n] end)
                if type(v) == "userdata" and try(function() return v:IsA("/Script/Engine.ActorComponent") end) == true then
                    local asset = try(function() return v:IsA("/Script/Engine.StaticMeshComponent") and v.StaticMesh or v:IsA("/Script/Engine.SkeletalMeshComponent") and v.SkeletalMesh or v:IsA("/Script/Niagara.NiagaraComponent") and v.Asset or nil end)
                    out[#out + 1] = string.format("%s=%s(%s)%s", n, name(v:GetClass()):gsub("Component", ""), type(asset) == "userdata" and name(asset) or "", try(function() return v.bVisible and "" or " unseen" end))
                elseif type(v) == "boolean" and not n:find("^bNet") then out[#out + 1] = n .. "=" .. tostring(v) end
            end)
            class = class:GetSuperStruct()
        end
    end)
    if not ok then out[#out + 1] = tostring(err):sub(1, 80) end
    return table.concat(out, " ")
end
local function state(o)
    local l = o:K2_GetActorLocation()
    local r = try(function() return o.RootComponent end)
    return string.format("at %.0f %.0f %.0f, being destroyed %s %s, hidden %s, root %s, eliminated %s", l.X, l.Y, l.Z, tostring(try(function() return o:IsActorBeingDestroyed() end)), tostring(try(function() return o.bActorIsBeingDestroyed end)), tostring(o.bHidden), name(r), tostring(try(function() return o.bIsEliminated end)))
end
local function look()
    local t = os.clock()
    looks = looks + 1
    for _, o in ipairs(FindAllOf("Actor") or {}) do
        if o:IsValid() then
            local key = o:GetAddress()
            local s = seen[key]
            local hidden, l = o.bHidden, o:K2_GetActorLocation()
            if not s then
                local class = name(o:GetClass())
                s = { class = class, x = l.X, y = l.Y, z = l.Z, hidden = hidden }
                seen[key] = s
                if not classes[class] then classes[class] = { all = 0, new = 0, gone = 0, hid = 0, moved = 0 } order[#order + 1] = class classes[class].made = class:find("^BP_") and try(function() return parts(o) end) or "" end
                classes[class].all = classes[class].all + 1
                if looks > 1 then classes[class].new = classes[class].new + 1 end
            end
            if hidden ~= s.hidden then s.hidden = hidden if not s.changed then s.changed = true classes[s.class].hid = classes[s.class].hid + 1 end end
            if not s.moved and (l.X - s.x) ^ 2 + (l.Y - s.y) ^ 2 + (l.Z - s.z) ^ 2 > 100 then s.moved = true classes[s.class].moved = classes[s.class].moved + 1 end
            s.last = looks
            -- the first of each class that jumps away or is being destroyed: before and after
            local now = o:IsActorBeingDestroyed()
            if class_done[s.class] ~= 2 and s.class:find("^BP_") and now and not s.dead then
                class_done[s.class] = (class_done[s.class] or 0) + 1
                drive.log("DEAD %s, was at %.0f %.0f %.0f, now %s", s.class, s.x, s.y, s.z, state(o))
                if class_done[s.class] == 1 then drive.log("    %s", parts(o):sub(1, 900)) end
            end
            if now then s.dead = true end
        end
    end
    spent = spent + os.clock() - t
end
local begin, next_ = nil, 0
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function() player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() opened = false end }, FROM) return true end },
    { "it plays", function(t) return t > 1 and opened and not player.busy() end, 30 },
    { "look", function(t)
        if t == 0 then player.speed(0.25) begin = player.position() end
        look()
        return player.position() - begin >= WINDOW
    end, 40 },
    { "tell", function()
        for _, s in pairs(seen) do if s.dead or s.last < looks then classes[s.class].gone = classes[s.class].gone + 1 end end
        drive.log("%d looks, %.0f ms each", looks, spent / looks * 1000)
        for _, class in ipairs(order) do
            local c = classes[class]
            if c.new + c.gone + c.hid + c.moved > 0 then drive.log("%s: %d, new %d, gone %d, hidden or shown %d, moved %d", class, c.all, c.new, c.gone, c.hid, c.moved) if c.made ~= "" then drive.log("    %s", tostring(c.made):sub(1, 700)) end end
        end
        -- how the game puts away what is dead or used up
        local shown = {}
        for _, class in ipairs{ "CrabEnemyC", "CrabDestructible", "CrabPickup", "CrabDamageArea" } do
            for _, o in ipairs(game.all(class)) do
                local s = seen[o:GetAddress()]
                local kind = name(o:GetClass())
                local l = o:K2_GetActorLocation()
                local dead = try(function() return o.bIsEliminated end) == true
                local far = s and (l.X - s.x) ^ 2 + (l.Y - s.y) ^ 2 + (l.Z - s.z) ^ 2 > 100
                local key = kind .. tostring(dead) .. tostring(far)
                shown[key] = (shown[key] or 0) + 1
                if shown[key] <= 2 then
                    local c = try(function() return o.Mesh end)
                    if type(c) ~= "userdata" or not game.valid(c) then c = try(function() return o.PickupNC end) end
                    if type(c) ~= "userdata" or not game.valid(c) then c = try(function() return o.DamageAreaNC end) end
                    local m = try(function() local r = c:K2_GetComponentLocation() local z = c:K2_GetComponentScale()
                        return string.format("part at %.0f %.0f %.0f, size %.2f, visible %s, hidden in game %s, registered/active %s", r.X, r.Y, r.Z, z.X, tostring(c.bVisible), tostring(c.bHiddenInGame), tostring(c:IsActive())) end)
                    drive.log("STATE %s dead %s moved %s: was %.0f %.0f %.0f, is %.0f %.0f %.0f, hidden %s, life %s, collides %s, %s", kind, tostring(dead), tostring(far), s and s.x or 0, s and s.y or 0, s and s.z or 0, l.X, l.Y, l.Z, tostring(o.bHidden), tostring(try(function() return o:GetLifeSpan() end)), tostring(try(function() return o:GetActorEnableCollision() end)), m)
                end
            end
        end
        for key, n in pairs(shown) do drive.log("COUNT %s %d", key, n) end
        player.close()
        return true
    end },
    { "back in the lobby", function(t) return t >= 1 and not opened and drive.inLobby() end, 30 },
    { "done", function() return drive.check(true, "looked") or true end },
}
