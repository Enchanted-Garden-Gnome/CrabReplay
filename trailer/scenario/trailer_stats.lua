-- Pictures of the menu, the run stats and the settings page for the trailer (cut.py) and the mod's page (nexus.py), off-screen:
-- clicks are imitated, on the test's own copy of the screens. REUSE=<a folder with recordings of a real, long run> for the menu;
-- trailer_run.stats in it, made with trailer_run.lua, is the run on the timeline.
local drive, list, files = require("drive"), require("list"), require("files")
local ui, menu, timeline, stats, settings = require("ui"), require("menu"), require("timeline"), require("stats"), require("settings")
local at
ui.mouse = function() if at then return at.x, at.y end end
local function to(text, all, part) local r = drive.textAt(text, all) if r then at = { x = r.x + r.w * (part or 0.5), y = r.y + r.h / 2 } end return r ~= nil end
local function click(where, text, all) return { "click " .. text, function() local ok = to(text, all) where.click() return drive.check(ok, "there is: " .. text) or true end } end
local function picture(name) return { "picture " .. name, function(t) if t == 0 then drive.shot(name) end return t >= 1 end } end
settings.read(nil)
local runs, run
local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "the menu", function()
        runs = list.runs()
        for _, r in ipairs(runs) do if not run or #r.clips > #run.clips then run = r end end
        table.sort(runs, function(a, b) return a.id > b.id end)
        menu.open{ build = run.build, runs = function() return runs end, hasStats = function() return true end, changed = function() end }
        return true
    end },
    { "a run", function() to(run.difficulty .. "  Win", true) menu.hover() return true end }, picture("menu_runs"),
    { "open it", function() menu.click() return true end },
    { "an island", function() to("Island 3 ", true) menu.hover() return true end }, picture("menu_islands"),
    click(menu, "Back"), click(menu, "Settings"), { "off it", function() at = { x = 5, y = 5 } menu.hover() return true end }, picture("settings"),
    { "the stats", function()
        menu.close()
        local s = stats.parse(files.readStats("trailer_run.stats"))
        drive.check(timeline.open{ run = s, title = "Prismatic, " .. #s.islands .. " islands", canPlay = function() return true end,
            play = function() end, onClose = function() end }, "open")
        return true
    end },
}
local function add(s) steps[#steps + 1] = s end
local function playhead(x) return { "playhead " .. x, function() at = { x = x, y = 480 } timeline.click() at = { x = 5, y = 5 } return true end } end
add(playhead(1330)) add(picture("overview"))
add(click(timeline, "Show inventory"))
for i = 0, 39 do add(playhead(200 + i * 40)) add(picture(string.format("play_%02d", i))) end
add(click(timeline, "More stats")) add(picture("more"))
for i = 1, 3 do add(click(timeline, ">")) add(picture("scroll_" .. i)) end
add{ "done", function() return drive.check(true, "pictures made") or true end }
drive.run(steps)
