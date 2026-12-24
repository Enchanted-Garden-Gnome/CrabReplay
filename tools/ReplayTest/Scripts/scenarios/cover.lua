-- The cover goes away once an island has loaded, whichever island is opened. Uses saved recordings (REUSE).
local drive, list = require("drive"), require("list")
local player, camera, bar, ui, game = require("player"), require("camera"), require("bar"), require("ui"), require("game")
require("settings").read(nil)
local clips = {}
for _, c in ipairs(list.runs()[1].clips) do if c.map and (c.length or 0) > 10 then clips[#clips + 1] = c end end
local open = false
local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end } }
for _, i in ipairs{ 2, 1, 2, 3 } do
    steps[#steps + 1] = { "open", function(t)
        if t == 0 then
            open = true
            bar.start()
            player.open(clips, i, { onClip = camera.start, onEnd = function() camera.stop() bar.stop() open = false end })
        end
        return t >= 1 and game.inReplay() and not player.busy()
    end, 40 }
    steps[#steps + 1] = { "cover", function(t)
        if t < 1.5 then return end
        local n = 0
        for _, w in ipairs(drive.all("UserWidget")) do
            local name = w:GetFName():ToString()
            if name:find("CrabReplay_cover", 1, true) then n = n + 1 drive.log("%s in viewport %s, parent %s", name, tostring(w:IsInViewport()), tostring(w:GetOuter():GetFName():ToString())) end
        end
        drive.check(not ui.shown("cover"), "no cover over island " .. clips[i].island, n .. " covers")
        player.close()
        return true
    end }
    steps[#steps + 1] = { "back", function(t) return t >= 1 and not open and drive.inLobby() end, 40 }
end
drive.run(steps)
