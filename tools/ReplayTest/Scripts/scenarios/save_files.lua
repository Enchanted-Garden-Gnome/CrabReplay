-- Does watching a replay change your saves? Start 1 records an island, start 2 waits in the lobby, start 3 watches
-- for the same time. The runner lists the files each start changed ("changed by start N").
local drive, list = require("drive"), require("list")
local WAIT = 20
local lobby = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 5 end } }
local function add(...) for _, s in ipairs{ ... } do lobby[#lobby + 1] = s end end
if drive.start == 1 then
    add({ "start a run", drive.newRun },
        { "arrive", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.isStarted() end, 40 },
        { "stay", function(t) drive.protect() return t >= 8 end }, { "clear it", drive.clearIsland, 45 }, { "take a portal", drive.takePortal, 40 },
        { "arrive again", function(t) drive.protect() return drive.gs().CurrentIsland == 2 and t >= 3 end, 40 },
        { "next", function() drive.nextStart() return "stop" end })
elseif drive.start == 2 then
    add({ "stay in the lobby", function(t) return t >= WAIT end, WAIT + 5 }, { "next", function() drive.nextStart() return "stop" end })
else
    local player, ended = require("player"), nil
    add({ "watch", function()
        player.open({ list.runs()[1].clips[1] }, 1, { onClip = function() drive.check(true, "the replay plays") end, onEnd = function() ended = true end })
        return true
    end }, { "back in the lobby", function() return ended end, 60 }, { "as long as before", function(t) return t >= 6 end })
end
drive.run(lobby)
