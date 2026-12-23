-- Every shot and enemy of a heavy fight must be in the replay. Start 1 fights for SECONDS (default 12) with many
-- weapon mods and goes on to island 2; start 2 plays island 1 and notes the same things, then jumps to 9 s and
-- notes them again. tools/compare_shots.py compares the three files. Needs a window: the mouse does the shooting.
local drive, list, shots = require("drive"), require("list"), require("shots")
local SECONDS = tonumber(drive.options.SECONDS) or 12

if drive.start == 1 then
    local began
    shots.watch(function() return drive.time() - (began or 0) end)
    -- the moment the mod's recording starts, everything counts
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPostPortal", function()
        if not began then began = drive.time() shots.on = true end
    end)
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPrePortal", function()
        if not began or not shots.on then return end
        shots.on = false
        local before = shots.count
        ExecuteInGameThreadWithDelay(1000, function() drive.log("%d shots in the second after entering the portal", shots.count - before) end)
    end)
    drive.run{
        { "wait for the lobby", drive.inLobby, 90 },
        { "let it settle", function(t) return t >= 3 end },
        { "get weapon mods", drive.giveMods },
        { "hold the fire button", function() drive.log("FIRE %d", SECONDS + 12) return true end },
        { "start a run", drive.newRun },
        { "arrive", function() return began ~= nil end, 40 },
        { "fight", function(t) drive.protect() drive.toughen() drive.aimAtNearest() if t == 6 then drive.shot("fight") end return t >= SECONDS end, SECONDS + 5 },
        { "clear the island", drive.clearIsland, 90 },
        { "take a portal", drive.takePortal, 40 },
        { "arrive on island 2", function() drive.protect() return drive.gs().CurrentIsland == 2 and drive.recording() end, 40 },
        { "give the files time", function(t)
            drive.protect()
            if t < 2 then return end
            shots.write("recorded")
            drive.nextStart()
            return "stop"
        end },
    }
    return
end

-- (the crash rule keeps an unfinished run for the next start, so island 1 is still there)
local player = require("player")
local clip, ended, playing
shots.watch(function() return player.position() end)
-- how many bullets are moving, twenty times a second while `counting`
local counting, flying, where = false, 0, {}
LoopInGameThreadWithDelay(50, function()
    if not counting then return end
    pcall(function()
        local now, n = {}, 0
        for _, p in ipairs(drive.all("CrabProjectile")) do
            if not p.bHidden then
                local key, l = p:GetAddress(), p:K2_GetActorLocation()
                now[key] = l.X + l.Y * 3
                if where[key] and where[key] ~= now[key] then n = n + 1 end
            end
        end
        where, flying = now, math.max(flying, n)
    end)
end)
local real -- the recording's real length: the player gets a longer one, so it stays at the end until told
local steps = {
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 3 end },
    { "find the recording", function()
        local run = list.runs()[1]
        clip = run and run.clips[1]
        drive.check(clip ~= nil and #run.clips == 1, "the finished island is kept, the unfinished one is not", run and #run.clips .. " recordings" or "no run")
        if not clip then drive.finishChecks() return "stop" end
        drive.log("%.1f s, %.1f MB", clip.length, clip.size / 1e6)
        real = clip.length
        clip.length = real + 60
        shots.on = true -- (the notes start over when the clip appears: before that its map was still loading)
        player.open({ clip }, 1, { onClip = function() playing = true shots.clear() end, onEnd = function(m) ended = m or "ok" end })
        return true
    end },
    { "it starts", function() return playing end, 20 },
    { "watch to the end", function(t)
        if t == 6 then drive.shot("played") end
        if player.position() < real + 0.5 then return end
        shots.write("played")
        return true
    end, 90 },
    { "jump to 9 s", function() shots.clear() player.jump(9) return true end }, -- (the run-up starts at 3 s)
    { "the jump ends", function() return not player.busy() end, 15 },
    { "bullets fly after a jump", function(t)
        counting = true
        if t < 1 then return end
        counting = false
        drive.shot("after_jump")
        return drive.check(flying > 0, "bullets move after a jump", flying .. " moving") or true
    end },
    { "watch to the end again", function()
        if player.position() < real + 0.5 then return end
        shots.write("jumped")
        player.close()
        return true
    end, 90 },
    { "back in the lobby", function() return ended end, 20 },
}
drive.run(steps)
