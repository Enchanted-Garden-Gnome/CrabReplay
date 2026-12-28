-- The menu during a run, without a window: the main key saves, then opens the menu, but not in a fight; changing the
-- fidelity, the run's stats, and stopping the recording. Runs the mod's own main.lua in here with imitated keys and
-- clicks: use NOMOD=1. offscreen makes pictures.
local drive, list, files = require("drive"), require("list"), require("files")
local ui = require("ui")
local scripts = package.path:match(";([^;]*CrabReplay/Scripts)/")

local bound, realBind = {}, RegisterKeyBind
RegisterKeyBind = function(key, fn) bound[key] = fn end
assert(loadfile(scripts .. "/main.lua"))()
RegisterKeyBind = realBind

local at
ui.mouse = function() if at then return at.x + 5, at.y + 5 end end
local said = {}
local function gs() return drive.gs() end
local function onIsland(n) return gs() and gs().CurrentIsland == n end
local function menuOpen() return ui.shown("menu") end
local function cursor() return drive.pc().bShowMouseCursor == true end
local function rate() return drive.kismet():GetConsoleVariableFloatValue("demo.RecordHz") end
local function heard(text) for _, s in ipairs(said) do if s == text then return true end end return false end

local steps = {}
local function step(name, fn, seconds) steps[#steps + 1] = { name, function(t) drive.protect() return fn(t) end, seconds } end
-- does something, waits a second, and looks
local function act(name, start, look)
    step(name, function(t)
        if t == 0 then said = {} start() end
        if t < 1 then return end
        at = nil
        look()
        return true
    end)
end
local function key(name, look) act(name, function() bound[Key.F9]() end, look) end
local function click(text, look)
    act("click " .. text, function()
        at = drive.textAt(text)
        if drive.check(at ~= nil, "there is: " .. text) then bound[Key.LEFT_MOUSE_BUTTON]() end
    end, look)
end
local function picture(name) if not (drive.options.OFFSCREEN == "1") then return end
    step("picture " .. name, function(t) if t == 0 then drive.shot(name) end return t >= 1.5 end) end
local function sees(text, all) drive.check(drive.textAt(text, all) ~= nil, "it says: " .. text) end
local function arrive(n) step("island " .. n, function(t) return onIsland(n) and (drive.isStarted() or drive.isCleared()) and t >= 3 end, 40) end
local function clear() step("clear it", drive.clearIsland, 60) end
local function portal(kind)
    step("take a portal", function(t)
        if kind then for _, p in ipairs(drive.all("CrabPortal")) do if p:HasAuthority() then p.IslandType = kind end end end
        return drive.takePortal(t)
    end, 40)
end

step("wait for the lobby", function() return pcall(drive.inLobby) and drive.inLobby() end, 90)
step("let it settle", function(t)
    if t == 0 then RegisterHook("/Script/CrabChampions.CrabPC:ClientInventoryEvent", function(_, text) said[#said + 1] = text:get():ToString() end) end
    return t >= 3
end)
step("start a run", drive.newRun)
arrive(1)
key("the key in a fight saves", function()
    drive.check(list.runs()[1].saved and not menuOpen() and heard("Replay will be saved"), "saved, and no menu")
    local at = list.runs()[1].clips[1].saved
    drive.check(at ~= nil and at > 2 and at < 20, "the moment is noted", tostring(at))
end)
key("again in a fight", function() drive.check(not menuOpen() and heard("Clear the island to open the menu"), "no menu, and it says why") end)
clear()
key("again, cleared", function()
    drive.check(menuOpen() and cursor(), "the menu is open")
    sees("This run") sees("REPLAY SAVED") sees("1 island  Replay saved", true) sees("This run is being recorded.")
    drive.check(drive.textAt("Replays") == nil and drive.textAt("RECORDING: ON") == nil, "no list of replays")
    drive.check(drive.recording() and math.abs(rate() - 30) < 0.1, "recording 30 a second", rate())
end)
picture("run")
click("Settings", function() sees("Replay fidelity") end)
click("Low", function()
    drive.check(math.abs(rate() - 8) < 0.1, "at once 8 a second", rate())
    drive.check(files.read(scripts .. "/settings.txt"):find("snapshotsPerSecond = 8\n", 1, true) ~= nil, "and kept in the file")
end)
picture("fidelity")
click("Back", function() sees("This run") end)
click("RUN STATS", function() drive.check(ui.shown("stats") and not menuOpen(), "the stats are open") sees("Saved at 0:", true) end)
picture("stats")
act("Esc", function() bound[Key.ESCAPE]() end, function() drive.check(menuOpen() and not ui.shown("stats") and cursor(), "back in the menu") end)
key("the key closes it", function() drive.check(not menuOpen() and not cursor(), "closed, and the mouse is the game's again") end)
key("and opens it", function() drive.check(menuOpen(), "open again") end)
act("a fight begins", function() gs().MatchState = 3 end, function()
    drive.check(not menuOpen() and not cursor(), "the menu closes by itself")
    gs().MatchState = 4
end)
portal()
arrive(2)
step("the fidelity on the next island", function() return drive.check(drive.recording() and math.abs(rate() - 8) < 0.1, "8 a second", rate()) or true end)
clear()
key("the menu", function() sees("2 islands  Replay saved", true) end)
click("STOP RECORDING", function()
    drive.check(not drive.recording(), "it stops at once")
    local clips = list.runs()[1].clips
    drive.check(#clips == 2 and clips[2].length and clips[2].length > 3 and list.fileSize(clips[2].file) ~= nil, "this island is kept until now", clips[2] and clips[2].length)
    sees("Recording is stopped", true) sees("RUN STATS")
    drive.check(drive.textAt("STOP RECORDING") == nil, "no button to stop")
end)
picture("stopped")
act("Esc closes it", function() bound[Key.ESCAPE]() end, function() drive.check(not menuOpen() and not cursor(), "closed") end)
portal(9)
arrive(3)
step("a shop", function() return drive.check(gs().CurrentIslandType == 9, "island 3 is a shop", "type " .. gs().CurrentIslandType .. ", state " .. gs().MatchState) or true end)
key("the menu in a shop", function()
    drive.check(menuOpen() and not drive.recording(), "open, and nothing is recorded")
    sees("2 islands  Replay saved", true)
end)
click("RUN STATS", function()
    drive.check(ui.shown("stats"), "the stats up to there are still open to see")
    drive.check(#list.runs()[1].clips == 2, "no recording was added")
end)
act("Esc again", function() bound[Key.ESCAPE]() end, function() drive.check(menuOpen(), "back in the menu") end)
key("close", function() drive.check(not menuOpen(), "closed") end)
step("to the lobby", drive.quitToLobby)
step("in the lobby", drive.inLobby, 40)
step("wait for the clean-up", function(t) return t >= 7 end)
key("the replay menu", function()
    local runs = list.runs()
    drive.check(#runs == 1 and runs[1].saved and #runs[1].clips == 2, "the saved run has the two islands")
    sees("Replays") sees("RECORDING: ON") sees("2 islands", true)
end)
local function clickOn(part, look)
    act("click on " .. part, function()
        at = drive.textAt(part, true)
        if drive.check(at ~= nil, "there is: " .. part) then bound[Key.LEFT_MOUSE_BUTTON]() end
    end, look)
end
clickOn("saved on island 1 at", function() sees("Saved here at", true) end)
picture("islands")
click("Stats", function() sees("Saved at 0:", true) end)
picture("saved_stats")
act("Esc from the stats", function() bound[Key.ESCAPE]() end, function() drive.check(menuOpen(), "back in the menu") end)
clickOn("Island 1  ", function() end)
steps[#steps + 1] = { "watch it", function(t) return t > 3 and ui.shown("bar") and not require("player").busy() end, 30 }
steps[#steps + 1] = { "the mark on the bar", function(t)
    if t == 0 then
        drive.check(drive.textAt("Saved here at", true) ~= nil, "it says when")
        drive.log("SHOT bar") require("game").console("shot showui")
    end
    return t >= 1.5
end }
steps[#steps + 1] = { "leave it", function(t) if t == 0 then bound[Key.ESCAPE]() end return t > 1 and drive.inLobby() end, 30 }
step("the lobby settles", function(t) return t >= 3 end)
step("another run", drive.newRun)
arrive(1)
step("is recorded", function()
    local runs = list.runs()
    return drive.check(drive.recording() and #runs == 2 and not runs[2].saved, "the next run is recorded again") or true
end)
drive.run(steps)
