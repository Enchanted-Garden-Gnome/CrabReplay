-- A fight of LENGTH seconds (default 600) on one island, then how long jumps take in its replay and
-- whether they land in the right place: the crab's crystals are the recording's clock, in tenths of a second.
-- HEAVY=1: with about 100 shots a second, needs a window. PAUSE=n: the game is paused for n s near the start.
local drive, list = require("drive"), require("list")
local LENGTH = tonumber(drive.options.LENGTH) or 600
if drive.start == 1 then
    local began, frames = nil, 0
    local arrived
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPostPortal", function() arrived = arrived or drive.time() end)
    LoopInGameThreadWithDelay(1, function()
        frames = frames + 1
        if arrived then pcall(function() drive.pc().PlayerState.Crystals = math.floor((drive.time() - arrived) * 10) end) end
    end)
    return drive.run{
        { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
        { "no limit on frames", function() drive.console("t.MaxFPS 0") return true end },
        { "get weapon mods", function()
            if drive.options.HEAVY then drive.giveMods() drive.log("FIRE %d", LENGTH + 15) end
            return true
        end },
        { "start a run", drive.newRun },
        { "arrive", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.isStarted() end, 40 },
        { "pause the game", function(t)
            local seconds = tonumber(drive.options.PAUSE)
            if not seconds then return true end
            drive.protect()
            if t < 5 then return end
            drive.statics():SetGamePaused(drive.pc(), t < 5 + seconds)
            if t < 5 + seconds then return end
            drive.log("was paused for %.0f s", seconds)
            return true
        end, 60 },
        { "fight for long", function(t)
            began = began or drive.time()
            if t == 0 then frames = 0 end
            drive.protect() drive.toughen() drive.aimAtNearest()
            return drive.time() - began >= LENGTH
        end, LENGTH + 60 },
        { "report", function()
            drive.log("%.1f frames per second of the island's time, %d enemies", frames / (drive.time() - began), #drive.enemies())
            return true
        end },
        { "clear it", drive.clearIsland, 45 }, { "take a portal", drive.takePortal, 40 },
        { "arrive again", function(t) drive.protect() if drive.gs().CurrentIsland ~= 2 or t < 4 then return end drive.nextStart() return "stop" end, 40 },
    }
end
local player = require("player")
-- where the replay really is
local function clock()
    for _, ps in ipairs(drive.all("CrabPS")) do
        if not ps:IsActorBeingDestroyed() and ps.Crystals > 0 then return ps.Crystals / 10 end
    end
    return 0
end
local shown, clip, asked
-- the longest time (of the player's clock) in which the replay did not move, and the last difference between the two
local last, since, still, off, waiting, landed
LoopInGameThreadWithDelay(1, function()
    if player.busy() then return end
    if waiting then waiting, landed, last, since, still = false, os.clock(), nil, player.position(), 0 end
    if not landed then return end
    pcall(function()
        local at, says = clock(), player.position()
        if at ~= last then last, since = at, says end
        still = math.max(still, says - since)
        off = says - at
    end)
end)
local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open it", function()
        clip = list.runs()[1].clips[1]
        drive.log("%.0f s, %.1f MB", clip.length, clip.size / 1e6)
        drive.check(clip.length >= LENGTH, "the recording is long enough", string.format("%.0f s", clip.length))
        player.open({ clip }, 1, { onClip = function() shown = true end, onEnd = function() end })
        return true
    end },
    { "it plays", function() return shown and not player.busy() end, 20 },
}
for _, part in ipairs{ 0.5, 0.9, 0.02, 0.75, 0.25, 0 } do
    steps[#steps + 1] = { "jump to " .. part, function()
        if not drive.check(player.isOpen() and not player.busy(), "the replay plays") then drive.finishChecks() return "stop" end
        asked, landed, waiting = os.clock(), nil, true
        player.jump(clip.length * part)
        return true
    end }
    steps[#steps + 1] = { "watch it for 3 s", function()
        if not landed or os.clock() - landed < 3 then return end
        drive.check(landed - asked <= 3, string.format("jump to %.0f s", clip.length * part), string.format("%.2f s", landed - asked))
        drive.check(still <= 0.4, "nothing stands still afterwards", string.format("at most %.2f s", still))
        drive.check(math.abs(off) <= 0.5, "it is where it says", string.format("%.2f s off", off))
        return true
    end, 60 }
end
drive.run(steps)
