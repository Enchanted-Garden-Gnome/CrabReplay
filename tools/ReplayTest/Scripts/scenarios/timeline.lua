-- The run timeline with made-up stats: pictures, clicks on its parts, and how long a very long run takes.
-- Off-screen; the mouse is made up as well (see "point").
local drive, sample = require("drive"), require("sample_run")
local ui, timeline = require("ui"), require("timeline")
local mouse = {}
ui.mouse = function() return mouse.x, mouse.y end
local function sees(text, all) return drive.textAt(text, all) ~= nil end
local function click(text, all)
    local r = drive.textAt(text, all)
    if not drive.check(r ~= nil, "there is: " .. text) then return end
    mouse = { x = r.x + r.w / 2, y = r.y + r.h / 2 }
    timeline.click()
end
local function picture(name) return { "picture " .. name, function(t) if t == 0 then drive.shot(name) end return t >= 1 end } end
local closed, watched = 0, nil
local function show(run, latest)
    local at = os.clock()
    timeline.open{ run = run, title = "Prismatic, " .. #run.islands .. " islands", latest = latest, saved = { island = 3, at = 21 }, canPlay = function(i) return i ~= 1 end,
        play = function(i, t) watched = { i, t } end, onClose = function() closed = closed + 1 end }
    return (os.clock() - at) * 1000
end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 2 end },
    { "open", function() drive.log("8 islands: %.0f ms", show(sample.run(8))) return true end }, picture("start"),
    { "symbols", function() return drive.check(not sees("Arena", true) and not sees("Shop", true) and not sees("Spiked", true) and not sees("Critical", true), "symbols instead of the types") or true end },
    { "inventory", function() click("Show inventory") click("More stats") drive.check(sees("Hide inventory") and sees("Damage dealt"), "both parts open") return true end },
    { "the moment of saving", function()
        click("Saved at 0:21")
        drive.check(sees("Island 3 at 0:21"), "a click on it goes there")
        return true
    end }, picture("saved"),
    { "a moment", function()
        local r = drive.textAt("+2 more") -- (on island 4)
        mouse = { x = r.x + r.w * 0.9, y = r.y + 100 }
        local at = os.clock()
        timeline.click()
        drive.log("a click on another island: %.0f ms", (os.clock() - at) * 1000)
        drive.check(sees("Island 4 at", true), "the playhead is on island 4")
        drive.check(sees("kills 0   crystals", true), "kills and crystals at that moment")
        return true
    end }, picture("inventory"),
    { "more items", function() click("+2 more") return true end }, picture("all_items"),
    { "scroll", function() click(">") click(">") click(">") drive.check(sees("Liquid Core"), "island 8 is shown") return true end }, picture("scrolled"),
    { "watch", function()
        click("Watch from here")
        drive.check(watched and watched[1] == 4 and watched[2] > 30 and not timeline.isOpen(), "starts the replay at that moment")
        return true
    end },
    { "a run from before the graphs", function()
        local text = sample.run(3):text():gsub("cnt=[^\n]*\n", "")
        show(require("stats").parse(text))
        drive.check(sees("no graph in older runs"), "says that there is no graph")
        return true
    end }, picture("older"), { "close it", function() click("Back") return true end },
    { "a very long run", function()
        local run = sample.run(100, 45)
        drive.log("text %d bytes", #run:text())
        local ms = show(run, true)
        drive.check(ms < 400, "100 islands and 45 items open quickly", string.format("%.0f ms", ms))
        click("Show inventory")
        return true
    end }, picture("long"),
    { "close", function() click("Back") return drive.check(closed == 2 and not ui.shown("stats") and not ui.shown("details"), "Back closes it") or true end },
}
