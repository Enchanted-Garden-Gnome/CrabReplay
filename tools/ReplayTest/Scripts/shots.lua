-- Notes every shot, every enemy and every other attack into a file, while recording and while playing back, to
-- compare the two (tools/compare_shots.py). Lines: "shot TIME PLACE KIND OWNER", "actor CLASS", "call NAME".
local drive = require("drive")
local shots = { shots = {}, others = {}, on = false, count = 0 } -- count: also while not on

local function className(o) return drive.valid(o) and o:GetClass():GetFName():ToString() or "none" end

-- clock() gives the seconds to write next to each shot
function shots.watch(clock)
    RegisterHook("/Script/CrabChampions.CrabLM:MulticastSpawnCosmeticProjectile", function(_, info, _, location)
        shots.count = shots.count + 1
        if not shots.on then return end
        pcall(function()
            local l, i = location:get(), info:get()
            shots.shots[#shots.shots + 1] = string.format("shot %.2f %.0f,%.0f,%.0f %s %s", clock(), l.X, l.Y, l.Z,
                i.ProjectileDA:GetFName():ToString(), className(i.OwningC))
        end)
    end)
    for _, class in ipairs{ "CrabEnemyC", "CrabBeam", "CrabStrike", "CrabDamageArea", "CrabTurret", "CrabChest" } do
        NotifyOnNewObject("/Script/CrabChampions." .. class, function(o)
            if not shots.on then return end
            pcall(function()
                local name = className(o)
                local partOfMap = name:find("TargetDummy", 1, true) or name:find("Chest_Secret", 1, true)
                if not partOfMap then shots.others[#shots.others + 1] = "actor " .. name end
            end)
        end)
    end
    for _, call in ipairs{ "CrabPlayerC:MulticastMelee", "CrabPlayerC:MulticastDash", "CrabPlayerC:MulticastFlip",
        "CrabPlayerC:MulticastAbility", "CrabPlayerC:MulticastShockwaveFX", "CrabPlayerC:MulticastSonicBoomFX" } do
        RegisterHook("/Script/CrabChampions." .. call, function()
            if shots.on then shots.others[#shots.others + 1] = "call " .. call:match(":Multicast(.*)") end
        end)
    end
end

-- Starts noting when the crab arrives. The island's own hazards (e.g. patches of ice) are there a moment earlier.
function shots.arrive()
    for _, area in ipairs(drive.all("CrabDamageArea")) do
        if not area:IsActorBeingDestroyed() and area:GetGameTimeSinceCreation() < 1 then
            shots.others[#shots.others + 1] = "actor " .. className(area)
            drive.log("already there: %s", className(area))
        end
    end
    shots.on = true
end

function shots.write(name)
    local f = assert(io.open(drive.options.OUT .. "/" .. name .. ".txt", "w"))
    f:write(table.concat(shots.shots, "\n"), "\n", table.concat(shots.others, "\n"), "\n")
    f:close()
    drive.log("%s: %d shots, %d others", name, #shots.shots, #shots.others)
end

function shots.clear() shots.shots, shots.others = {}, {} end

return shots
