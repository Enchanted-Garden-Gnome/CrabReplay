-- The recording switch and the settings page, without a window: clicks and keys are imitated, on the test's own copy
-- of the menu. Pictures show how it looks.
local drive, ui, game, menu = require("drive"), require("ui"), require("game"), require("menu")
local settings, keys = require("settings"), require("keys")
local at, held, changed = nil, {}, 0
ui.mouse = function() if at then return at.x + 5, at.y + 5 end end
local keyDown = game.keyDown
game.keyDown = function(pc, name) keyDown(pc, name) return held[name] or false end -- (the real question must work, too)
local function click(text)
    at = drive.textAt(text)
    if not drive.check(at ~= nil, "there is: " .. text) then return end
    menu.click()
    at = nil
end
local function sees(text, all) return drive.check(drive.textAt(text, all) ~= nil, "it says: " .. text) end
local function press(name) held = {} menu.listen() held = { [name] = true } menu.listen() held = {} end
local function picture(name) return { "picture " .. name, function(t) if t == 0 then drive.shot(name) end return t >= 1.5 end } end
local run = { id = 1, date = "2026-12-23 08:10", difficulty = "Prismatic", state = "unfinished", saved = true, build = "2470",
    clips = { { island = 1, type = "Arena", map = "Tropical_Arena_A", length = 21, size = 425520 } } }
settings.read(nil)
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 2 end },
    { "open", function()
        for _, k in ipairs(keys.all()) do if k.ue4ss and not Key[k.ue4ss] then drive.check(false, "UE4SS knows " .. k.ue4ss) end end
        menu.open{ build = "2470", runs = function() return { run } end, hasStats = function() return true end,
            changed = function() changed = changed + 1 end }
        return sees("RECORDING: ON") or true
    end },
    picture("on"),
    { "off", function()
        click("RECORDING: ON")
        sees("RECORDING: OFF") sees("New runs are not recorded.")
        return drive.check(settings.get("record") == 0 and changed == 1, "recording is off, and saved") or true
    end },
    picture("off"),
    { "settings", function() click("RECORDING: OFF") sees("RECORDING: ON") click("Settings") sees("Save run / open menu") return true end },
    picture("page"),
    { "nothing sticks out", function()
        local w, h = ui.size()
        for _, text in ipairs{ "Hide the controls", "Fly faster", "Left Shift", "Low: small files", "Esc closes", "Page" } do
            local r = drive.textAt(text, true)
            if r then drive.check(r.x >= (w - 980) / 2 and r.x + r.w <= (w + 980) / 2 and r.y + r.h <= (h + 780) / 2, text .. " is inside the window") end
        end
        return true
    end },
    { "another key", function()
        click("Space")
        sees("Press a key...")
        return drive.check(drive.pc().bShowMouseCursor == true, "the mouse stays") or true
    end },
    picture("waiting"),
    { "choose it", function()
        press("H")
        drive.check(settings.get("pause") == "H" and settings.get("hide") == "SpaceBar", "swapped with the control that had it")
        drive.check(changed == 3, "and saved", changed)
        click("F9") press("LeftShift")
        sees("Left Shift cannot be used", true)
        press("F10")
        return drive.check(settings.get("key") == "F10", "another main key") or true
    end },
    picture("changed"),
    { "Esc keeps the key", function()
        click("Left Shift")
        drive.check(menu.keepKey() and settings.get("flyFaster") == "LeftShift" and menu.isOpen(), "the menu stays")
        click("Reset all")
        drive.check(settings.get("pause") == "SpaceBar" and settings.get("key") == "F9", "the defaults are back")
        click("Back")
        return sees("RECORDING: ON") or true
    end },
    { "close", function(t)
        if t == 0 then menu.close() end
        if t < 1 then return end
        return drive.check(not ui.shown("menu") and not drive.pc().bShowMouseCursor, "closed, and the mouse is the game's again") or true
    end },
    { "a run can still be started", drive.newRun },
    { "the crab is there", function(t) drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.pawn() ~= nil and t >= 2 end, 40 },
}
