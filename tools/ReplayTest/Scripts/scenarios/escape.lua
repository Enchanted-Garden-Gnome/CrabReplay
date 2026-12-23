-- Leaving a replay at any moment while it starts: always back in a lobby that works. Start 1 records two islands.
local drive, list = require("drive"), require("list")
if drive.start == 1 then return drive.recordTwoIslands() end
local player, game = require("player"), require("game")
local clips, ended
local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) clips = list.runs()[1].clips return t >= 3 end } }
for _, ms in ipairs{ 0, 20, 60, 120, 250, 500, 900, 1500, 2500 } do
    steps[#steps + 1] = { "leave after " .. ms .. " ms", function()
        ended = 0
        player.open(clips, 1, { onClip = function() end, onEnd = function() ended = ended + 1 end })
        if ms == 0 then player.close() else ExecuteInGameThreadWithDelay(ms, function() player.close() end) end
        return true
    end }
    steps[#steps + 1] = { "it ends", function(t) return ended > 0 and t >= 3 end, 25 }
    steps[#steps + 1] = { "the lobby stays", function(t)
        if t < 1.5 then return end
        local g, portals = drive.gs(), 0
        for _, p in ipairs(drive.all("CrabPortal")) do if p:HasAuthority() then portals = portals + 1 end end
        drive.log("ended %d, island %s, crab %s, %d portals, replay %s, open %s", ended, tostring(g and g.CurrentIsland),
            tostring(drive.pawn() ~= nil), portals, tostring(game.inReplay()), tostring(player.isOpen()))
        return drive.check(ended == 1 and drive.inLobby() and not game.inReplay() and not player.isOpen(), "back in the lobby after leaving at " .. ms .. " ms") or true
    end }
end
steps[#steps + 1] = { "start a run", drive.newRun }
steps[#steps + 1] = { "it starts and records", function()
    drive.protect()
    return drive.gs() and drive.gs().CurrentIsland == 1 and drive.recording() and #drive.enemies() > 0
end, 40 }
steps[#steps + 1] = { "good", function() return drive.check(true, "a run starts as usual") end }
drive.run(steps)
