-- The fights for the trailer: a run over three islands with a well-equipped crab that keeps moving. The mod records it
-- and the real F9 saves it. trailer/record.sh films the screen meanwhile, for the live part.
local drive, list = require("drive"), require("list")
local GEAR = {
    { island = 1, weapon = "AutoRifle", level = 3, mods = { "Epic/DA_WeaponMod_TripleShot", "Epic/DA_WeaponMod_ArcShot", "Common/DA_WeaponMod_RapidFire", "Legendary/DA_WeaponMod_FireballShot" } },
    { island = 8, biome = 4, weapon = "RocketLauncher", level = 3, mods = { "Legendary/DA_WeaponMod_TorpedoShot", "Epic/DA_WeaponMod_XShot" } },
    { island = 22, biome = 2, weapon = "Minigun", level = 3, mods = { "Epic/DA_WeaponMod_Supercharged", "Epic/DA_WeaponMod_ThornShot" } },
}
local SECONDS = tonumber(drive.options.SECONDS) or 24
local TOUGH = 6 -- the enemies live this many times as long
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end

local function gear(set)
    drive.equip(set.weapon)
    local ps = drive.pc().PlayerState
    for _, m in ipairs(set.mods) do
        local path = "/Game/Blueprint/Pickup/WeaponMod/" .. m
        local full = path .. "." .. m:match("[^/]+$")
        local da = StaticFindObject(full)
        if not drive.valid(da) then pcall(LoadAsset, path) da = StaticFindObject(full) end
        local n = #ps.WeaponMods + 1
        local _ = ps.WeaponMods[n]
        ps.WeaponMods[n].WeaponModDA = da
        ps.WeaponMods[n].InventoryInfo.Level = set.level
    end
    ps.NumWeaponModSlots = 24
    ps:OnRep_Inventory()
    return true
end

-- Every frame: circle the nearest enemy, look at it, but turn smoothly.
local fighting, yaw, pitch, side, flip = false, nil, 0, 1, 0
LoopInGameThreadWithDelay(1, function() pcall(function()
    if not fighting then return end
    drive.protect()
    local pawn, pc = drive.pawn(), drive.pc()
    local me, best, near = pawn:K2_GetActorLocation(), nil, math.huge
    for _, e in ipairs(drive.enemies()) do
        local l = e:K2_GetActorLocation()
        local d = math.sqrt((l.X - me.X) ^ 2 + (l.Y - me.Y) ^ 2)
        if d < near then best, near = l, d end
    end
    if not best then return end
    if os.clock() > flip then side, flip = -side, os.clock() + 4 end
    local dx, dy = (best.X - me.X) / near, (best.Y - me.Y) / near
    local pull = near > 1800 and 1 or near < 900 and -0.7 or 0.1
    pawn:AddMovementInput({ X = dx * pull - dy * side, Y = dy * pull + dx * side, Z = 0 }, 1, true)
    local wantYaw, wantPitch = math.deg(math.atan(dy, dx)), math.deg(math.atan(best.Z - me.Z, near)) - 6
    yaw = yaw or wantYaw
    local turn = (wantYaw - yaw + 180) % 360 - 180
    yaw, pitch = yaw + turn * 0.08, pitch + (wantPitch - pitch) * 0.08
    pc:SetControlRotation({ Pitch = pitch, Yaw = yaw, Roll = 0 })
end) end)

local tough = {}
local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 5 end },
    { "clean picture", function() drive.console("t.MaxFPS 60") return true end },
    { "start a run", drive.newRun },
}
for n, set in ipairs(GEAR) do
    local function add(s) steps[#steps + 1] = s end
    add{ "arrive " .. n, function() drive.protect() return island() == set.island and drive.isStarted() end, 40 }
    add{ "gear", function() return gear(set) end }
    if n == 1 then add{ "fire", function() drive.log("FIRE %d", 200) return true end } end
    add{ "fight", function(t)
        if t == 0 and GEAR[n + 1] then -- (the game picks the next map from this list well before the portal)
            local order = drive.gs().BiomeOrder
            for i = 1, #order do order[i] = GEAR[n + 1].biome end
        end
        if t == 0 then drive.log("CLIP fight%d start, type %s", n, tostring(drive.gs().CurrentIslandType)) fighting, yaw = true, nil end
        if n == 1 and t == 5 then drive.input("REALKEY F9") end
        if t > 0 and t % 5 == 0 then drive.pawn():ServerDash(1) end
        if t % 2 == 0 then drive.log("%d enemies", #drive.enemies()) end
        for _, e in ipairs(drive.enemies()) do
            local h = e.HC.HealthInfo
            local id = e:GetFName():ToString()
            if not tough[id] then tough[id] = true h.CurrentMaxHealth = h.CurrentMaxHealth * TOUGH h.CurrentHealth = h.CurrentHealth * TOUGH end
        end
        return t >= SECONDS or t > 10 and #drive.enemies() == 0
    end, 40 }
    add{ "end of fight", function() drive.log("CLIP fight%d end", n) return true end }
    add{ "the next biome", function()
        local nextSet, g = GEAR[n + 1], drive.gs()
        if nextSet then g.CurrentIsland = nextSet.island - 1 end
        return true
    end }
    add{ "clear it", drive.clearIsland, 60 }
    add{ "a portal", function(t)
        fighting = false
        return drive.takePortal(t)
    end, 40 }
end
steps[#steps + 1] = { "the files", function(t)
    drive.protect()
    if t < 4 then return end
    local run = list.runs()[1]
    for _, c in ipairs(run.clips) do drive.log("recording %s %s %s %.0f s %.1f MB", c.island, c.type, tostring(c.map), c.length or 0, (c.size or 0) / 1e6) end
    return drive.check(run.saved, "saved") or true
end }
drive.run(steps)
