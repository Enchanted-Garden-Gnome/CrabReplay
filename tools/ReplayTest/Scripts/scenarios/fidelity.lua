-- What snapshots cost in a heavy fight on island FROM (default 28), and whether every shot is in the replay at each
-- rate. Start 1 first switches the rate every half second in one recording: frame rates drift by 20 % within a minute,
-- far more than recording costs, so only moments next to each other can be compared. "Every frame" shows what one
-- snapshot takes. Then it makes a recording at each rate, while this script fires 120 numbered shots a second; start 2
-- plays them and looks for the numbers. Works headless; use NORECORD=1 and PORTAL=4 (an arena, with many enemies).
local drive = require("drive")
local FROM = tonumber(drive.options.FROM) or 28
local RATES = { 30, 15, 8 }
local SECONDS, SHOTS, MAX_ENEMIES = 4, 120, 40
local out = drive.options.OUT .. "/"

if drive.start == 1 then
    local recorder, settings, game = require("recorder"), require("settings"), require("game")
    settings.read(nil)
    local turns = {}
    for i, hz in ipairs(RATES) do turns[i] = { hz = hz } end
    local SLICES = { 0.01, 8, 1000, 30, 15, 1000, 0.01, 30, 8, 15 } -- snapshots a second
    local SLICE, SKIP, COST_SECONDS = 0.5, 0.1, 45
    local costing, slice, slices, sums = nil, nil, 0, {}
    local measuring, fired, owed, last = false, 0, 0, os.clock()
    local da, lm
    LoopInGameThreadWithDelay(1, function()
        local now = os.clock()
        local step = now - last
        last = now
        if costing then
            local n = (now - costing) // SLICE
            if n ~= slice then
                slice, slices = n, slices + 1
                drive.console("demo.RecordHz " .. SLICES[slices % #SLICES + 1])
            elseif now - costing - n * SLICE > SKIP then
                local hz = SLICES[slices % #SLICES + 1]
                local sum = sums[hz] or { 0, 0 }
                sum[1], sum[2] = sum[1] + 1, sum[2] + step
                sums[hz] = sum
            end
        end
        if not measuring then return end
        owed = math.min(owed + step * SHOTS, 20)
        while owed >= 1 do
            owed, fired = owed - 1, fired + 1
            lm:MulticastSpawnCosmeticProjectile({ ProjectileDA = da, Dir = { X = 0, Y = 0, Z = 1 }, OwningC = drive.pawn(), LesserProjectileType = 0,
                bIsParentLesserProjectile = false }, drive.pawn(), { X = fired, Y = 0, Z = 9000 })
        end
    end)
    local function fight() drive.protect() drive.toughen() end
    local steps = {
        { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
        { "find a bullet", function() da = drive.all("CrabProjectileDA")[1] return drive.valid(da) end },
        { "no limit on frames", function() drive.console("t.MaxFPS 0") drive.console("r.VSync 0") return true end },
        { "start a run", drive.newRun },
        { "arrive", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.isStarted() end, 40 },
        { "clear it", drive.clearIsland, 45 },
        { "take a portal", function(t) if drive.takePortal(t) then drive.gs().CurrentIsland = FROM - 1 return true end end, 40 },
        { "arrive again", function() drive.protect() return drive.gs().CurrentIsland == FROM and drive.isStarted() end, 40 },
        { "until all enemies are there", function(t)
            fight()
            if t < 18 then return end
            for i, e in ipairs(drive.enemies()) do if i > MAX_ENEMIES then drive.kill(e) end end
            for _, m in ipairs(drive.all("CrabLM")) do if m:HasAuthority() and not m:IsActorBeingDestroyed() then lm = m end end
            return t >= 20 and lm ~= nil
        end, 30 },
    }
    steps[#steps + 1] = { "what a snapshot costs", function(t)
        if t == 0 then if not recorder.start("crabreplay_cost.replay") then error("no recording") end end
        fight()
        recorder.check()
        if t == 1 then costing, owed, measuring = os.clock(), 0, true end
        if t < COST_SECONDS + 1 then return end
        costing, measuring = nil, false
        recorder.stop()
        local function ms(hz) return sums[hz][2] / sums[hz][1] * 1000 end
        local none, each = ms(0.01), ms(1000) - ms(0.01)
        for _, hz in ipairs{ 0.01, 8, 15, 30, 1000 } do drive.log("rate %s: %.3f ms a frame, %d frames", hz, ms(hz), sums[hz][1]) end
        drive.log("COST %d enemies: one snapshot takes %.2f ms", #drive.enemies(), each)
        for _, hz in ipairs(RATES) do drive.log("COST at %d a second: %.1f %% of the time (measured directly: %.1f %%)", hz, hz * each / 10, (1 - none / ms(hz)) * 100) end
        return true
    end, COST_SECONDS + 10 }
    local results = {}
    for n, turn in ipairs(turns) do
        local name = string.format("crabreplay_fid%d.replay", turn.hz)
        steps[#steps + 1] = { "turn " .. n .. ": " .. turn.hz, function(t)
            if t == 0 then
                settings.set("snapshotsPerSecond", turn.hz)
                if not recorder.start(name) then error("no recording") end
                turn.map = game.maps()[1]
            end
            fight()
            if t == 1 then turn.first, owed, measuring = fired + 1, 0, true end -- (after the eager start)
            recorder.check()
            if t < SECONDS + 1 then return end
            measuring = false
            turn.last = fired
            return true
        end, SECONDS + 5 }
        steps[#steps + 1] = { "stop", function(t)
            if t == 0.5 then turn.length = recorder.stop() end -- (the last shots are in it, too)
            if t < 1.5 then return end
            local size = require("files").io().size(name)
            drive.log("rate %d: %d enemies, %d shots, %.2f MB a minute", turn.hz, #drive.enemies(), turn.last - turn.first + 1, size / 1e6 / turn.length * 60)
            results[#results + 1] = string.format("%d %s %s %.3f %d %d", turn.hz, name, turn.map, turn.length, turn.first, turn.last)
            return true
        end }
    end
    steps[#steps + 1] = { "next start", function()
        local f = assert(io.open(out .. "recordings.txt", "w"))
        f:write(table.concat(results, "\n"), "\n") f:close()
        drive.nextStart()
        return "stop"
    end }
    return drive.run(steps)
end

local player = require("player")
local seen, ended = {}, nil
RegisterHook("/Script/CrabChampions.CrabLM:MulticastSpawnCosmeticProjectile", function(_, _, _, l)
    local at = l:get()
    if at.Z == 9000 then local n = math.floor(at.X + 0.5) seen[n] = (seen[n] or 0) + 1 end
end)
local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end } }
for line in io.lines(out .. "recordings.txt") do
    local hz, name, map, length, first, last = line:match("(%d+) (%S+) (%S+) (%S+) (%d+) (%d+)")
    steps[#steps + 1] = { "watch " .. name, function(t)
        if t == 0 then
            seen, ended = {}, nil
            player.open({ { file = name, map = map, length = tonumber(length), island = 1 } }, 1, { onClip = function() end, onEnd = function() ended = true end })
        end
        return ended
    end, 60 }
    steps[#steps + 1] = { "compare", function(t)
        if not drive.inLobby() or t < 3 then return end
        local lost = 0
        for n = tonumber(first), tonumber(last) do if not seen[n] then lost = lost + 1 end end
        drive.check(lost == 0, "every shot at " .. hz .. " a second", string.format("%d of %d lost", lost, last - first + 1))
        return true
    end, 40 }
end
drive.run(steps)
