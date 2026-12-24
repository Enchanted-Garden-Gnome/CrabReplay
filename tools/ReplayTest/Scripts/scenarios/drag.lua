-- Dragging on the timeline and turning the view with the real mouse. Uses recordings made before (REUSE); needs a
-- window in front. OLD=1: without freeing the cursor over the controls, as in version 1.0.1; must fail.
local drive, list = require("drive"), require("list")
require("settings").read(nil)
local player, camera, bar, game, ui = require("player"), require("camera"), require("bar"), require("game"), require("ui")
if drive.options.OLD then camera.freeCursor = function() end end
local clip
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do if not clip and c.map and (c.length or 0) > 30 then clip = c end end end
if not clip then return drive.finish(false, "there is no long enough recording") end
local opened, seen, yaw = false, {}, nil
local function view() return game.controller():GetViewTarget():K2_GetActorRotation().Yaw end
LoopInGameThreadWithDelay(100, function()
    if opened and player.busy() and not player.opening() then seen[#seen + 1] = player.position() / clip.length end
end)
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function()
        bar.start()
        player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() bar.stop() opened = false end })
        return true
    end },
    { "it plays", function() return opened and not player.busy() end, 30 },
    { "drag from 0.1 to 0.8", function(t)
        if t < 1 then return end
        if t == 1 then
            local r, w, h = bar.timeline(), ui.size()
            seen = {}
            drive.input(string.format("DRAG %.4f %.4f %.4f", (r.x + r.w * 0.1) / w, (r.x + r.w * 0.8) / w, (r.y + r.h / 2) / h))
        end
        if t < 9 or player.busy() then return end
        local most, middle = 0, 0
        for _, p in ipairs(seen) do
            most = math.max(most, p)
            if p > 0.2 and p < 0.7 then middle = middle + 1 end
        end
        drive.check(math.abs(most - 0.8) < 0.03, "the timeline follows the mouse to the end", string.format("to %.2f", most))
        drive.check(middle >= 5, "and all the way there", middle .. " times in between")
        return true
    end, 20 },
    { "the pointer leaves the controls and turns the view", function(t)
        if t == 0 then player.pause(true) yaw = view() drive.input("TURN 300 0") end
        if t < 4 then return end
        drive.check(math.abs(view() - yaw) > 5, "the view turns", string.format("%.0f degrees", view() - yaw))
        player.close()
        return true
    end },
    { "back in the lobby", function(t) return t >= 1 and not opened and drive.inLobby() end, 30 },
}
