-- The settings page with the real mouse and keys: other keys for two controls, the recording switch, and a run in
-- which nothing is recorded and the crab still obeys. Needs a window.
local drive, list, files, ui = require("drive"), require("list"), require("files"), require("ui")
local FILE = package.path:match(";([^;]*CrabReplay/Scripts)/") .. "/settings.txt"
local function saved(line) return ("\n" .. files.read(FILE)):find("\n" .. line .. "\n", 1, true) ~= nil end
local function sees(text) return drive.textAt(text, true) ~= nil end
local function closed() return not ui.shown("menu") end
local function until_(name, begin, done, what)
    return { name, function(t)
        if t == 0 then begin() end
        if not done() and t < 8 then return end
        return drive.check(done(), what) or true
    end }
end
local function press(key, done, what) return until_("press " .. key, function() drive.input("REALKEY " .. key) end, done, what) end
local function click(text, done, what)
    return until_("click " .. text, function() drive.check(drive.clickText(text), "there is: " .. text) end, done, what)
end
local said = {}
local from
local function x() local l = drive.pawn():K2_GetActorLocation() return l end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t)
        if t == 0 then RegisterHook("/Script/CrabChampions.CrabPC:ClientInventoryEvent", function(_, text) said[text:get():ToString()] = true end) end
        return t >= 3
    end },
    press("F9", function() return sees("RECORDING: ON") end, "the menu opens"),
    click("Settings", function() return sees("Save run / open menu") end, "the settings"),
    click("Space", function() return sees("Press a key") end, "it waits for a key"),
    press("ENTER", function() return saved("pause = Enter") end, "Enter is chosen, and in the file"),
    { "no chat", function() drive.shot("enter") return drive.check(sees("Save run / open menu"), "the page is still there") or true end },
    click("F9", function() return sees("Press a key") end, "it waits for the main key"),
    press("ESC", function() return not sees("Press a key") and sees("Save run / open menu") end, "Esc keeps the key and the page"),
    click("F9", function() return sees("Press a key") end, "again"),
    press("F10", function() return saved("key = F10") end, "F10 is chosen, and in the file"),
    { "it does nothing else", function(t) if t < 1 then return end return drive.check(sees("Save run / open menu"), "the page stays open") or true end },
    click("Back", function() return sees("RECORDING: ON") end, "back to the list"),
    click("RECORDING: ON", function() return sees("RECORDING: OFF") and saved("record = 0") end, "recording is off, and in the file"),
    press("F9", function() return not closed() end, "the old key does nothing"),
    press("F10", closed, "the new key closes the menu"),
    press("F10", function() return sees("RECORDING: OFF") end, "and opens it"),
    press("ESC", closed, "Esc closes it"),
    { "start a run", drive.newRun },
    { "island 1", function(t) drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.pawn() ~= nil and t >= 4 end, 40 },
    { "not recorded", function() return drive.check(not drive.recording() and #list.runs() == 0, "nothing is recorded") or true end },
    press("F10", function() return said["Recording is off"] end, "the key says that recording is off"),
    { "the crab walks", function(t)
        drive.protect()
        if t == 0 then from = x() drive.input("KEY W 1500") end
        if t < 4 then return end
        local to = x()
        return drive.check(math.abs(to.X - from.X) + math.abs(to.Y - from.Y) > 200, "W still moves the crab") or true
    end },
}
