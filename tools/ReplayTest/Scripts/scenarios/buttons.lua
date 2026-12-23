-- The buttons in the game's menus and the stats screen, with the real key and mouse. Needs a window.
-- The pause menu is a centred list with a button every 67 units; the game leaves out the ones that do nothing.
local drive, list = require("drive"), require("list")
local ui, game = require("ui"), require("game")

local function pauseShown()
    local pc = drive.pc()
    local menu = pc and pc.InGameMenuUI
    return drive.valid(menu) and menu:IsInViewport() and menu:IsVisible()
end
local function sees(text, all) return drive.textAt(text, all) ~= nil end
local function stats() return ui.shown("stats") end
local function act(name, input, done, what)
    return { name, function(t)
        drive.protect()
        if t < 1 then return end -- (a new menu needs a moment)
        if t == 1 then input() end
        if not done() and t < 9 then return end
        return drive.check(done(), what) or true
    end }
end
local function key(k) return function() drive.input("REALKEY " .. k) end end
local function look(name, b)
    local t = b:GetChildAt(0)
    local c, d, e = t.ColorAndOpacity.SpecifiedColor, b.ColorAndOpacity, b.BackgroundColor
    drive.log("%s: button opacity %.2f color %.2f %.2f, background %.2f, text opacity %.2f color %.2f %.2f, hovered %s, focus %s", name, b:GetRenderOpacity(),
        d.R, d.A, e.A, t:GetRenderOpacity(), c.R, c.A, tostring(b:IsHovered()), tostring(b:HasKeyboardFocus()))
end
local function at(text)
    return function()
        local list, n, at = drive.pc().InGameMenuUI.ResumeButton:GetParent(), 0, nil
        for i = 0, list:GetChildrenCount() - 1 do
            local b = list:GetChildAt(i)
            if b:GetVisibility() ~= 1 and b:GetVisibility() ~= 2 then
                n = n + 1
                local said = b:GetChildAt(0):GetText():ToString()
                look(said, b)
                if said == text then at = n end
            end
        end
        if drive.check(at ~= nil, "there is: " .. text) then drive.clickAt(960, 540 + (at - (n + 1) / 2) * 67) end
    end
end
local function text(s, all) return function() drive.check(drive.clickText(s, all), "there is: " .. s) end end
local function stays(name, holds, what)
    return { name, function(t) drive.protect() if t < 1.5 then return end return drive.check(holds(), what) or true end }
end
local function saved() local r = list.runs()[1] return r ~= nil and r.saved end

drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 7 end },
    act("pause in the lobby", key("ESC"), pauseShown, "Esc opens the pause menu"),
    act("Replays", at("REPLAYS"), function() return ui.shown("menu") and not pauseShown() end, "Replays closes it and opens the replay menu"),
    act("close", key("ESC"), function() return not ui.shown("menu") end, "Esc closes the replay menu"),
    stays("nothing else opens", function() return not pauseShown() end, "and only that"),
    { "start a run", drive.newRun },
    { "island 1", function() drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.recording() and #drive.enemies() > 0 end, 40 },
    { "clear it", drive.clearIsland, 60 }, { "take a portal", drive.takePortal, 40 },
    { "island 2", function(t) drive.protect() return drive.gs().CurrentIsland == 2 and drive.recording() and t >= 6 end, 40 },
    act("pause", key("ESC"), pauseShown, "Esc opens the pause menu"),
    act("Save Replay", at("SAVE REPLAY"), saved, "Save Replay saves the run"),
    { "picture", function(t) if t == 0 then drive.shot("saved") end return t >= 1.5 end },
    act("Esc after saving", key("ESC"), function() return not pauseShown() end, "Esc still resumes the game"),
    act("pause again", key("ESC"), pauseShown, "Esc opens the pause menu"),
    { "picture", function(t) if t == 0 then drive.shot("saved_again") end return t >= 1.5 end },
    act("Run Stats", at("RUN STATS"), function() return stats() and not pauseShown() end, "Run Stats opens the stats"),
    { "picture", function(t) if t == 0 then drive.shot("stats") end return t >= 1.5 end },
    act("inventory", text("Show inventory"), function() return sees("Hide inventory") end, "Show inventory opens it"),
    act("close the stats", key("ESC"), function() return not stats() and pauseShown() end, "Esc goes back to the pause menu"),
    stays("the pause menu stays", pauseShown, "and only that"),
    act("again", at("RUN STATS"), stats, "the stats open again"),
    act("Back", text("Back"), function() return not stats() and pauseShown() end, "Back goes back, too"),
    { "picture", function(t) if t == 0 then drive.shot("back") end return t >= 1.5 end },
    act("resume", key("ESC"), function() return not pauseShown() end, "Esc resumes the game"),
    stays("the game goes on", function() return not drive.statics():IsGamePaused(drive.pc()) and not drive.pc().bShowMouseCursor end, "running, without a cursor"),
    { "to the lobby", drive.quitToLobby }, { "in the lobby", drive.inLobby, 40 }, { "settled", function(t) return t >= 7 end },
    act("F9 in the lobby", key("F9"), function() return sees("Replays") end, "F9 opens the replay menu"),
    act("the run", text("islands", true), function() return sees("Stats") end, "the run has stats"),
    act("its stats", text("Stats"), stats, "Stats opens them"),
    act("back", key("ESC"), function() return not stats() and sees("Stats") end, "Esc goes back to the run"),
    act("its stats again", text("Stats"), stats, "and in again"),
    act("a moment", function() local r = drive.textAt("1  Arena") if not r then return drive.check(false, "there is: island 1") end drive.clickAt(r.x + r.w / 2, r.y + 300) end, function() return sees("Island 1 at", true) and not sees("Island 1 at 0:00") end, "a click chooses a moment"),
    act("watch", text("Watch from here"), function() return game.inReplay() and not stats() end, "Watch from here starts the replay"),
    { "it plays", function(t) return t >= 5 end },
    act("leave", key("ESC"), drive.inLobby, "Esc goes back to the lobby"),
}
