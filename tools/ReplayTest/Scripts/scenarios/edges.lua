-- A shot in every frame from arriving on an island until after 0.4 s, and again from entering the portal on: all of
-- them must be in the replay, as long as the island is there. Each shot's place is its number, so none is confused.
local drive, list = require("drive"), require("list")
local out = drive.options.OUT .. "/"
local function levelManager() for _, m in ipairs(drive.all("CrabLM")) do if m:HasAuthority() and not m:IsActorBeingDestroyed() then return m end end end

local OWN = drive.options.OWN == "1" -- experiment: record from here (NORECORD=1), from the moment the portal lets go
if drive.start == 1 then
    if OWN then
        require("settings").read(nil)
        local recorder, game, done = require("recorder"), require("game"), false
        RegisterHook("/Script/CrabChampions.CrabPC:ClientOnEnteredPortal", function()
            if done then return end done = true
            drive.log("started %s, maps %d", tostring(recorder.start("own.replay")), #game.maps())
        end)
        RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPrePortal", function()
            if not done then return end
            local map = game.maps()[1]
            ExecuteInGameThreadWithDelay(150, function()
                if not map then return end
                local f = io.open(out .. "own.txt", "w") f:write(map, " ", recorder.stop()) f:close()
            end)
        end)
    end
    local n, from, phase, lines, da = 0, nil, nil, {}, nil
    local function fire()
        local lm, pawn = levelManager(), drive.pawn()
        if not (lm and pawn) then return end
        n = n + 1
        lm:MulticastSpawnCosmeticProjectile({ ProjectileDA = da, Dir = { X = 0, Y = 0, Z = 1 }, OwningC = pawn, LesserProjectileType = 0,
            bIsParentLesserProjectile = false }, pawn, { X = n, Y = 0, Z = 9000 })
        lines[#lines + 1] = string.format("%d %s %.3f", n, phase, drive.time() - from)
    end
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPostPortal", function()
        if drive.gs().CurrentIsland == 1 then phase, from = "arrive", drive.time() pcall(fire) end
    end)
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPrePortal", function()
        if drive.gs().CurrentIsland == 1 then phase, from = "leave", drive.time() end
    end)
    LoopInGameThreadWithDelay(1, function()
        if not phase then return end
        if drive.time() - from > (phase == "arrive" and 0.4 or 0.3) then phase = nil return end
        local ok, e = pcall(fire)
        if not ok then drive.log("could not fire: %s", tostring(e)) phase = nil end
    end)
    return drive.run{
        { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
        { "find a bullet", function()
            da = drive.all("CrabProjectileDA")[1] -- (any will do)
            if da then drive.log("%s", da:GetFName():ToString()) end
            return drive.valid(da)
        end },
        { "start a run", drive.newRun },
        { "arrive", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.isStarted() end, 40 },
        { "stay", function(t) drive.protect() return t >= 2 end }, { "clear it", drive.clearIsland, 45 }, { "take a portal", drive.takePortal, 40 },
        { "arrive again", function(t)
            drive.protect()
            if drive.gs().CurrentIsland ~= 2 or t < 3 then return end
            local f = assert(io.open(out .. "shots.txt", "w")) f:write(table.concat(lines, "\n"), "\n") f:close()
            drive.nextStart() return "stop"
        end, 40 },
    }
end

local player = require("player")
local seen, shown, ended = {}, false, nil
RegisterHook("/Script/CrabChampions.CrabLM:MulticastSpawnCosmeticProjectile", function(_, _, _, l)
    local n = math.floor(l:get().X + 0.5)
    if l:get().Z == 9000 then
        seen[n] = shown and "seen" or seen[n] or "early"
        if n < 6 then drive.log("shot %d, %s, player at %.3f, busy %s", n, tostring(shown), player.position(), tostring(player.busy())) end
    end
end)
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "watch", function() 
        local clip
        if OWN then
            local map, length = io.open(out .. "own.txt"):read("a"):match("(%S+) (%S+)")
            clip = { file = "own.replay", map = map, length = tonumber(length), island = 1 }
        else clip = list.runs()[1].clips[1] end
        player.open({ clip }, 1, { onClip = function() shown = true end, onEnd = function() ended = true end }) return true end },
    { "how many enemies", function(t)
        if t < 5 then return end
        local n = 0
        for _, e in ipairs(drive.all("CrabEnemyC")) do if not e:IsActorBeingDestroyed() then n = n + 1 end end
        drive.log("%d enemies in the replay", n) return true
    end },
    { "back in the lobby", function() return ended end, 60 },
    { "compare", function()
        local count = { arrive = { 0, 0 }, leave = { 0, 0 } }
        for line in io.lines(out .. "shots.txt") do
            local n, phase, t = line:match("(%d+) (%a+) ([%d.]+)")
            local c = count[phase]
            if seen[tonumber(n)] == "seen" then c[1] = c[1] + 1 else c[2] = c[2] + 1 drive.log("lost: %s %s at %s (%s)", n, phase, t, tostring(seen[tonumber(n)])) end
        end
        drive.check(count.arrive[1] > 5 and count.arrive[2] == 0, "every shot from arriving on", string.format("%d seen, %d lost", table.unpack(count.arrive)))
        drive.check(count.leave[1] > 0, "shots while entering the portal", string.format("%d seen, %d lost", table.unpack(count.leave)))
        return true
    end },
}
