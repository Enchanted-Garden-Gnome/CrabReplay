-- The controls while watching, through the mod itself with real keys and clicks. Start 1 records and saves two
-- islands, start 2 opens them from the menu. Needs a window.
local drive = require("drive")
if drive.start == 1 then return drive.recordTwoIslands(true) end

local ui, game, bar = require("ui"), require("game"), require("bar")
local function sees(text, all) return drive.textAt(text, all) ~= nil end
local function position() -- in seconds, as the bar says
    local _, shown = drive.textAt(" / ", true)
    if not shown then return -1 end
    local m, s, lm, ls = shown:match("(%d+):(%d+) / (%d+):(%d+)")
    return m * 60 + s, lm * 60 + ls
end
local function paused() local pc = game.controller() return pc ~= nil and game.statics():IsGamePaused(pc) end
local function speed() return game.controller():GetWorld().PersistentLevel.WorldSettings.DemoPlayTimeDilation end
local covered = {} -- what was seen: the cover's text, and "still"
LoopInGameThreadWithDelay(100, function()
    pcall(function() if game.inReplay() then for _, t in ipairs{ "Jumping...", "Loading..." } do covered[t] = covered[t] or sees(t) end covered.still = covered.still or ui.shown("still") end end)
end)

-- Does it and waits until done() (at most 8 s), then checks it. input: "KEY C", or a function.
local before
local function try(what, input, done, detail)
    return { what, function(t)
        if t == 0 then
            before = position()
            if type(input) == "string" then drive.input(input) else drive.check(input(), "there is a place to click") end
            return
        end
        if not done() and t < 8 then return end
        return drive.check(done(), what, detail and tostring(detail())) or true
    end }
end
local function click(text) return function() return drive.clickText(text) end end
local function near(offset) return function() return not ui.shown("still") and math.abs(position() - before - offset) <= 1 end end
local function nameHidden() return game.replayCrab().PlayerNameWC:GetUserWidgetObject():GetRenderOpacity() == 0 end

drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 3 end },
    try("the menu opens", "REALKEY F9", function() return sees("2 islands", true) end),
    try("the run opens", function() return drive.clickText("2 islands", true) end, function() return sees("Island 1  ", true) end),
    try("the replay starts, with the controls", function() return drive.clickText("Island 1  ", true) end, function() return sees("Previous") and position() >= 0 end),
    { "the island's name", function() return drive.check(sees("Island 1  Tropical"), "it says Island 1  Tropical") or true end },
    { "it runs", function(t)
        if t == 0 then before = position() end
        if t < 3 then return end
        return drive.check(position() - before >= 2 and position() - before <= 4, "the time goes on", position() - before) or true
    end },
    try("Space pauses", "KEY SPACE", function() return paused() and sees("Play") end),
    { "picture", function(t) if t == 0 then drive.shot("bar") end return t >= 1.5 end },
    try("Right goes 5 s on, still paused", "KEY RIGHT", function() return near(5)() and paused() end, position),
    try("Left goes 5 s back", "KEY LEFT", function() return near(-5)() and paused() end, position),
    { "the still", function() return drive.check(covered.still and not covered["Jumping..."], "a still hides the jump, not a dark cover") or true end },
    try("a click on the timeline goes there", function()
        local r = bar.timeline()
        drive.clickAt(r.x + r.w / 2, r.y + r.h / 2)
        return true
    end, function() local p, length = position() return not ui.shown("still") and math.abs(p - length / 2) <= 2 end, position),
    try("Space plays again", "KEY SPACE", function() return not paused() and sees("Pause") end),
    try(". is faster", "KEY PERIOD", function() return sees("2x") and speed() == 2 end),
    try(", is slower", "KEY COMMA", function() return sees("1x") and speed() == 1 end),
    try("the - button too", click("-"), function() return sees("0.5x") and speed() == 0.5 end),
    try("and the + button", click("+"), function() return sees("1x") and speed() == 1 end),
    try("the Pause button", click("Pause"), paused),
    try("C changes the camera", "KEY C", function() return sees("Camera: free") end),
    try("the camera button too", click("Camera: free"), function() return sees("Camera: follow") end),
    try("H hides everything", "KEY H", function() return not sees("Previous") and nameHidden() and not game.controller().bShowMouseCursor end),
    { "picture", function(t) if t == 0 then drive.shot("hidden") end return t >= 1.5 end },
    try("H shows it again", "KEY H", function() return sees("Previous") and not nameHidden() and game.controller().bShowMouseCursor end),
    -- (still paused)
    try("Next goes to island 2", click("Next"), function() return sees("Island 2  ", true) and not sees("Loading...") and position() >= 0 end),
    { "the cover for loading", function() return drive.check(covered["Loading..."], "a cover hides the loading") or true end },
    { "wait", function(t) return t >= 2 end },
    try("Previous goes back to island 1", click("Previous"), function() return sees("Island 1  Tropical") end),
    { "wait again", function(t) return t >= 2 end },
    try("Esc leaves", "KEY ESC", drive.inLobby),
    { "nothing is left", function(t)
        if t < 2 then return end
        return drive.check(not ui.shown("bar") and not ui.shown("cover") and not drive.pc().bShowMouseCursor, "no controls and no cursor in the lobby") or true
    end },
}
