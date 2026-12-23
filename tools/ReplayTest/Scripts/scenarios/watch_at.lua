-- "Watch from here": a replay begins at a moment of an island. Uses recordings made before: REUSE=keep_two.
local drive, list, player = require("drive"), require("list"), require("player")
local clips, ended, reached
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open island 2 at 20 s", function()
        clips = list.runs()[1].clips
        drive.log("island 2 lasts %.1f s", clips[2].length)
        player.open(clips, 2, { onClip = function() end, onEnd = function(m) ended = m or "no message" end }, 20)
        return true
    end },
    { "it plays", function() if not player.busy() then reached = player.position() return true end end, 20 },
    { "check", function() return drive.check(player.index() == 2 and reached >= 19.9 and reached < 21, "island 2 at 20 s", string.format("%.1f s", reached)) or true end },
    { "the island before begins at its start", function(t)
        if t == 0 then player.previousClip() return end
        if player.busy() then return end
        return drive.check(player.index() == 1 and player.position() < 2, "island 1 from its start", string.format("%.1f s", player.position())) or true
    end, 20 },
    { "leave", function() player.close() return true end }, { "in the lobby", function() return ended ~= nil and drive.inLobby() end, 30 },
}
