-- The replay menu, with the real key and mouse. Start 1: the empty menu, then two islands and the save key.
-- Start 2: the lists, deleting, and watching from the second island. Needs a window.
local drive, list = require("drive"), require("list")
local ui, game = require("ui"), require("game")

local function sees(text, all) return drive.textAt(text, all) ~= nil end
local function press(name, key, done, what)
    return { name, function(t)
        if t == 0 then drive.input("REALKEY " .. key) end
        drive.protect()
        if not done() and t < 8 then return end
        return drive.check(done(), what) or true
    end }
end
local function click(text, done, what, all)
    return { "click " .. text, function(t)
        if t == 0 then drive.check(drive.clickText(text, all), "there is: " .. text) end
        if not done() and t < 8 then return end
        return drive.check(done(), what) or true
    end }
end
local function picture(name) return { "picture", function(t) if t == 0 then drive.shot(name) end return t >= 1.5 end } end
local function closed() return not ui.shown("menu") end
local function usual() local pc = drive.pc() return not pc.bShowMouseCursor end

if drive.start == 1 then
    return drive.run{
        { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
        press("open", "F9", function() return sees("No saved replays yet. Press F9", true) end, "the empty menu says what to do"),
        picture("empty"),
        press("Esc", "ESC", closed, "Esc closes it"),
        { "the mouse is the game's again", function() return drive.check(usual(), "no cursor after closing") or true end },
        press("open again", "F9", function() return ui.shown("menu") end, "it opens again"),
        press("the key", "F9", closed, "the key closes it too"),
        { "start a run", drive.newRun },
        { "island 1", function() drive.protect() return drive.gs().CurrentIsland == 1 and drive.recording() and #drive.enemies() > 0 end, 40 },
        press("save", "F9", function() return list.runs()[1].saved end, "the run is saved"),
        { "no menu in a run", function() return drive.check(closed(), "no menu in a run") or true end },
        { "clear it", drive.clearIsland, 90 }, { "take a portal", drive.takePortal, 40 },
        { "island 2", function() drive.protect() return drive.gs().CurrentIsland == 2 and drive.recording() end, 40 },
        { "stay a while", function(t) drive.protect() return t >= 10 end },
        { "clear it too", drive.clearIsland, 90 }, { "take a portal again", drive.takePortal, 40 },
        { "next start", function(t) drive.protect() if t < 3 then return end if drive.finishedBadly() then return "stop" end drive.nextStart() return "stop" end },
    }
end

local run = list.runs()[1]
local function inList() return sees("Replays") and sees("2 islands", true) end
local function inRun() return sees("Back") and sees("Island 2  ", true) end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    press("open", "F9", inList, "the menu lists the run"),
    { "what it says", function()
        local _, title = drive.textAt(run.date, true)
        local _, detail = drive.textAt("2 islands", true)
        return drive.check(title and title:find("Unfinished", 1, true) and detail:find("MB", 1, true), "date, result and size", tostring(title) .. " / " .. tostring(detail)) or true
    end },
    picture("runs"),
    click("2 islands", inRun, "a click lists its islands", true),
    { "nothing sticks out", function()
        local w = ui.size()
        local hint = drive.textAt("Click an island", true)
        return drive.check(hint and hint.x + hint.w <= w / 2 + 490, "the hint is inside the window") or true
    end },
    picture("islands"),
    click("Back", inList, "Back goes back"),
    click("2 islands", inRun, "in again", true),
    click("Delete", function() return sees("Delete this replay?") end, "Delete asks first"),
    picture("delete"),
    click("Keep", inRun, "Keep keeps it"),
    { "it is kept", function() return drive.check(#list.runs() == 1, "still in the list") or true end },
    click("Island 2  ", function() return game.inReplay() end, "a click on an island starts it", true),
    { "it plays that island", function(t)
        if t < 5 then return end
        drive.check(game.replayState().CurrentIsland == 2, "island 2")
        drive.shot("playing")
        return drive.check(game.replayCrab() ~= nil and closed(), "the crab is there, the menu is gone") or true
    end },
    { "after its end, the lobby", drive.inLobby, 40 },
    { "let it settle", function(t) return t >= 7 end },
    { "still there after watching", function()
        local r = list.runs()[1]
        return drive.check(r and r.saved and #r.clips == 2 and r.state == "unfinished", "watching changed nothing in the list", r and r.state) or true
    end },
    press("open again", "F9", inList, "the menu opens after watching"),
    click("2 islands", inRun, "the run", true),
    click("Delete", function() return sees("Delete it") end, "Delete asks"),
    click("Delete it", function() return #list.runs() == 0 end, "the run is gone"),
    { "its files", function() return drive.check(not list.fileSize(run.clips[1].file) and not list.fileSize(run.clips[2].file), "its files are gone") or true end },
    { "empty", function() return drive.check(sees("No saved replays yet.", true), "back in the empty list") or true end },
    press("close", "ESC", closed, "closed"),
    { "start a run", drive.newRun },
    { "it starts", function() drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.recording() end, 40 },
}
