-- Choosing a replay right after arriving in the lobby, while the mod still waits to decide on the last run: it must
-- say so at once. Start 2: Esc calls it off. Start 3: it starts by itself. Needs a window and a saved run of two
-- islands: tools/game_test.sh early SETTLE=15000 REUSE=<an earlier run of the bar scenario>
local drive, ui, game = require("drive"), require("ui"), require("game")
local function sees(text) return drive.textAt(text, true) ~= nil end
local clicked
local steps = {
    { "wait for the lobby", drive.inLobby, 90 },
    { "open the menu at once", function(t) if t == 0 then drive.input("REALKEY F9") end return sees("2 islands") end },
    { "the run", function(t) if t == 0 then drive.clickText("2 islands", true) end return sees("Island 1  ") end },
    { "play it", function(t)
        if t == 0 then drive.clickText("Island 1  ", true) end
        if ui.shown("menu") then return end
        clicked = os.clock()
        return true
    end },
    { "it says so", function()
        drive.check(not game.inReplay(), "the replay is not there yet (or this tests nothing)")
        return drive.check(sees("Loading..."), "it says that it is loading") or true
    end },
}
local rest = drive.start == 2 and {
    { "Esc", function(t) if t == 0 then drive.input("REALKEY ESC") end return not sees("Loading...") or t >= 1.5 end },
    { "called off", function() return drive.check(not sees("Loading..."), "Esc calls it off") or true end },
    { "nothing comes later", function(t)
        if t < 14 then return end
        return drive.check(drive.inLobby() and not game.inReplay() and not ui.shown("cover") and not ui.shown("bar"), "still in the lobby, nothing on screen") or true
    end },
    { "a run starts", drive.newRun },
    { "it is recorded", function() drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.recording() end, 40 },
    { "next start", function() if drive.finishedBadly() then return "stop" end drive.nextStart() return "stop" end },
} or {
    { "it starts by itself", function(t)
        if not (game.inReplay() and ui.shown("bar")) and t < 20 then return end
        return drive.check(game.inReplay() and ui.shown("bar"), "it starts by itself", string.format("%.1f s after the click", os.clock() - clicked)) or true
    end, 25 },
}
for _, s in ipairs(rest) do steps[#steps + 1] = s end
drive.run(steps)
