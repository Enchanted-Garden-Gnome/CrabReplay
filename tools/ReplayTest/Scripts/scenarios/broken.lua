-- Recordings that will not play (start 1 makes a saved run of five), and a run that starts while the menu is open.
-- Everything through the mod itself, with the real key and mouse. Needs a window.
local drive, list, files = require("drive"), require("list"), require("files")
if drive.start == 1 then
    return drive.run{
        { "wait for the lobby", drive.inLobby, 90 },
        { "the folder is there", function() return files.ready() end },
        { "write broken recordings", function()
            local lines = { "crabreplay=1", "run=1700000000|2026-12-22 15:00|Gold|finished|1|win|2470" }
            for i = 1, 5 do
                local name = "crabreplay_1700000000_00" .. i .. "_170000000" .. i .. ".replay"
                local f = io.open(files.folder .. name, "wb") f:write(string.rep("not a recording ", 500)) f:close()
                lines[#lines + 1] = "clip=" .. name .. "|" .. i .. "|Arena|Tropical_Arena_A|60|8000"
            end
            lines[#lines + 1] = "end=1"
            files.io().write(table.concat(lines, "\n") .. "\n")
            drive.nextStart()
            return "stop"
        end },
    }
end

local ui, game = require("ui"), require("game")
local said, asked
RegisterHook("/Script/CrabChampions.CrabPC:ClientInventoryEvent", function(_, text) said = text:get():ToString() end)
local function sees(text) return drive.textAt(text, true) ~= nil end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 7 end },
    { "open the menu", function(t) if t == 0 then drive.input("REALKEY F9") end return sees("5 islands") end },
    { "the run", function(t) if t == 0 then drive.clickText("5 islands", true) end return sees("Island 1  ") end },
    { "play it", function(t) if t == 0 then drive.clickText("Island 1  ", true) end return not ui.shown("menu") end },
    { "a cover at once", function() asked = os.clock() return drive.check(sees("Loading..."), "it says that it is loading") or true end },
    { "it gives up", function(t) return said ~= nil or t >= 28 end, 30 },
    { "with a message, soon, in the lobby", function()
        drive.check(said == "This replay could not be played", "the message", tostring(said))
        drive.check(os.clock() - asked < 15, "soon", string.format("%.0f s", os.clock() - asked))
        drive.check(drive.inLobby() and not game.inReplay(), "in the lobby")
        drive.check(not ui.shown("cover") and not ui.shown("bar"), "nothing is left on the screen")
        return drive.check(list.runs()[1] and #list.runs()[1].clips == 5, "the run is still in the list") or true
    end },
    { "open the menu again", function(t) if t == 0 then drive.input("REALKEY F9") end return ui.shown("menu") end },
    { "start a run behind it", drive.newRun },
    { "island 1", function() drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.recording() end, 40 },
    { "the menu is gone", function(t)
        drive.protect()
        if t < 1 then return end
        drive.check(not ui.shown("menu"), "the menu closes when a run starts")
        return drive.check(not drive.pc().bShowMouseCursor, "and the mouse is the game's") or true
    end },
}
