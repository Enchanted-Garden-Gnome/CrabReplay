-- The save key, pressed for real: twice on island 1, then to the lobby, where the run must still be there.
-- Needs a window.
local drive, list = require("drive"), require("list")
local said = {}
local function listen()
    RegisterHook("/Script/CrabChampions.CrabPC:ClientInventoryEvent", function(_, text)
        said[#said + 1] = text:get():ToString()
        drive.log("the game says: %s", said[#said])
    end)
end
local function heard(text) for _, s in ipairs(said) do if s == text then return true end end return false end
local function presses(name, text)
    return { name, function(t)
        if t == 0 then drive.input("REALKEY F9") end
        drive.protect()
        if not heard(text) and t < 8 then return end
        return drive.check(heard(text), "it says: " .. text) or true
    end }
end

drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) if t == 0 then listen() end return t >= 3 end },
    { "start a run", drive.newRun },
    { "island 1", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.recording() and #drive.enemies() > 0 end, 40 },
    { "a run is not saved by itself", function() return drive.check(list.runs()[1].saved == false, "not saved yet") or true end },
    presses("press the key", "Replay will be saved"),
    { "it is saved", function() return drive.check(list.runs()[1].saved, "saved in the list") or true end },
    presses("press it again", "Clear the island to open the menu"),
    { "to the lobby", drive.quitToLobby },
    { "in the lobby", drive.inLobby, 40 },
    { "wait for the clean-up", function(t) return t >= 7 end },
    { "the run is there", function()
        local runs = list.runs()
        drive.check(#runs == 1 and runs[1].saved and #runs[1].clips == 1, "the saved run is kept", #runs .. " runs")
        return drive.check(runs[1] and list.fileSize(runs[1].clips[1].file) ~= nil, "with its recording") or true
    end },
}
