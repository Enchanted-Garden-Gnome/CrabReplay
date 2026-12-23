-- What recording costs in a heavy fight on island FROM (default 28): enemies that do not die and about 150 shots a
-- second, with the recorder off and on in turns. Reports frames per second, the slowest frames and MB a minute.
-- PORTAL=4 makes it an arena (many enemies). The mod itself must not record: run with NORECORD=1. The engine writes a full snapshot every 30 s; FULL=4 makes that every 4 s, to see what one costs. HZ=15 records with 15 snapshots a second. Needs a window.
local drive = require("drive")
local FROM = tonumber(drive.options.FROM) or 28
local recorder, settings = require("recorder"), require("settings")
settings.read("snapshotsPerSecond = " .. (drive.options.HZ or 30))
local fired = 0
RegisterHook("/Script/CrabChampions.CrabLM:MulticastSpawnCosmeticProjectile", function() fired = fired + 1 end)
local SECONDS = 8
local turns = {} -- off on on off, three times: a fight that slowly gets heavier weighs on both alike
for _ = 1, 3 do for _, on in ipairs{ false, true, true, false } do turns[#turns + 1] = { on, SECONDS } end end
local MAX_ENEMIES = 40

local frames, last, measuring = {}, nil, false
LoopInGameThreadWithDelay(1, function() -- (once per frame)
    local now = os.clock()
    if measuring and last then frames[#frames + 1] = now - last end
    last = now
end)
local onAll, offAll = { 0, 0 }, { 0, 0 } -- frames, seconds
local function report(name, seconds, length, bytes)
    table.sort(frames, function(a, b) return a > b end)
    local sum = 0
    for _, f in ipairs(frames) do sum = sum + f end
    local all = name == "on " and onAll or offAll
    all[1], all[2] = all[1] + #frames, all[2] + sum
    drive.log("TURN %s: %.1f frames a second, 1 of 100 slower than %.1f ms, slowest %.1f %.1f %.1f ms%s", name, #frames / sum,
        frames[math.max(1, #frames // 100)] * 1000, frames[1] * 1000, frames[2] * 1000, frames[3] * 1000,
        bytes and string.format(", %.1f MB in %.0f s = %.1f MB a minute", bytes / 1e6, length, bytes / 1e6 / length * 60) or "")
end

local function fight() drive.protect() drive.toughen() drive.aimAtNearest() end
local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "get weapon mods", drive.giveMods },
    { "no limit on frames", function() drive.console("t.MaxFPS 0") drive.console("r.VSync 0")
        if drive.options.FULL then drive.console("demo.CheckpointUploadDelayInSeconds " .. drive.options.FULL) end return true end },
    { "start a run", drive.newRun },
    { "arrive", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.isStarted() end, 40 },
    { "clear it", drive.clearIsland, 45 },
    { "take a portal", function(t) if drive.takePortal(t) then drive.gs().CurrentIsland = FROM - 1 return true end end, 40 },
    { "arrive again", function() drive.protect() return drive.gs().CurrentIsland == FROM and drive.isStarted() end, 40 },
    { "weapon mods again if they are gone", function()
        if #drive.pc().PlayerState.WeaponMods < 5 then drive.giveMods() end
        drive.log("%d weapon mods", #drive.pc().PlayerState.WeaponMods)
        return true
    end },
    { "hold the fire button", function() drive.log("FIRE %d", 200) return true end },
    { "until all enemies are there", function(t)
        fight()
        if t < 18 then return end
        for i, e in ipairs(drive.enemies()) do if i > MAX_ENEMIES then drive.kill(e) end end
        return t >= 20
    end, 30 },
}
for n, turn in ipairs(turns) do
    local file, bytes = "crabreplay_load" .. n .. ".replay", nil
    steps[#steps + 1] = { "turn " .. n, function(t)
        fight()
        if t == 0 then
            drive.log("%d enemies", #drive.enemies())
            measuring, last, frames, fired = true, nil, {}, 0
            if turn[1] and not recorder.start(file) then error("no recording") end
        end
        recorder.check()
        if t < turn[2] then return end
        measuring = false
        drive.log("%d enemies, %.0f shots a second", #drive.enemies(), fired / t)
        turn.length = turn[1] and recorder.stop()
        return true
    end, turn[2] + 5 }
    steps[#steps + 1] = { "report", function(t)
        fight()
        if t < 1.5 then return end -- (the engine is still writing)
        report(turn[1] and "on " or "off", turn[2], turn.length, turn[1] and require("files").io().size(file))
        return true
    end }
end
steps[#steps + 1] = { "a picture", function(t) if t == 0 then drive.shot("fight")
        local on, off = onAll[1] / onAll[2], offAll[1] / offAll[2]
        drive.log("ALL recording %.1f, not recording %.1f frames a second: %+.1f %%", on, off, (on / off - 1) * 100) end return t > 1.5 and drive.check(true, "measured") end }
drive.run(steps)
