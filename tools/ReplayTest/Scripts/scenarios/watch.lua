-- Plays two short recordings with a missing one between them, returns to the lobby and starts a run; then tries a
-- list with nothing but a missing file. Start 1 makes the recordings, start 2 watches.
local drive, list = require("drive"), require("list")

if drive.start == 1 then
    local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun } }
    for i = 1, 4 do
        steps[#steps + 1] = { "island " .. i, function() drive.protect() return drive.gs().CurrentIsland == i and drive.recording() end, 40 }
        if i < 4 then
            steps[#steps + 1] = { "clear it", drive.clearIsland, 90 }
            steps[#steps + 1] = { "take a portal", drive.takePortal, 40 }
        end
    end
    steps[#steps + 1] = { "next start", function(t) drive.protect() if t < 2 then return end drive.nextStart() return "stop" end }
    return drive.run(steps)
end

local player = require("player")
local clips, seen, ended, askedAt = nil, {}, nil, nil
local callbacks = { onClip = function(i) seen[#seen + 1] = i drive.log("shows clip %d", i) end, onEnd = function(m) ended = m or "no message" end }
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 3 end },
    { "open three recordings, the second one missing", function()
        clips = list.runs()[1].clips
        drive.check(#clips == 3, "three recordings", tostring(#clips))
        clips[2].file = "crabreplay_none.replay"
        player.open(clips, 1, callbacks)
        return true
    end },
    { "the first plays", function() return #seen == 1 and not player.busy() end, 20 },
    { "go near its end", function() player.jump(999) return true end },
    { "the third follows by itself", function() return #seen == 2 and not player.busy() end, 30 },
    { "pause, speed", function(t)
        if t == 0 then player.pause(true) return end
        if t == 0.5 then askedAt = player.position() return end
        if t < 1.5 then return end
        drive.check(player.position() == askedAt, "the clock stands still while paused")
        player.speed(0.25) player.pause(false)
        return true
    end },
    { "slow motion", function(t)
        if t == 0 then askedAt = player.position() return end
        if t < 2 then return end
        local moved = player.position() - askedAt
        drive.check(moved > 0.3 and moved < 0.75, "2 s at a quarter speed", string.format("%.2f s", moved))
        return true
    end },
    { "leave", function() drive.check(seen[1] == 1 and seen[2] == 3, "the missing one is skipped") askedAt = os.clock() player.close() return true end },
    { "back in the lobby", function() return ended and drive.inLobby() end, 30 },
    { "check", function()
        drive.check(os.clock() - askedAt <= 5, "within 5 s", string.format("%.1f s", os.clock() - askedAt))
        drive.check(ended == "no message", "no message", ended)
        ended = nil
        player.open({ clips[2] }, 1, callbacks)
        return true
    end },
    { "only a missing file: a message, still in the lobby", function() return ended end, 20 },
    { "check the message", function()
        drive.check(ended == "This replay could not be played", "the message", ended)
        return drive.check(drive.inLobby(), "in the lobby") or true
    end },
    { "let it settle again", function(t) return t >= 3 end },
    { "start a run", drive.newRun },
    { "it starts and records", function() drive.protect() return island() == 1 and drive.recording() and #drive.enemies() > 0 end, 40 },
    { "check the list", function() return drive.check(#list.runs() == 1 and #list.runs()[1].clips == 1, "the new run is being recorded") or true end },
}
