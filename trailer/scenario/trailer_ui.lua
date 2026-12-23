-- Films the mod's own screens with the real key and mouse: the menu, and the controls while watching.
-- Use with REUSE=<the folder with the recorded fights> and MOUSE=1.
local drive = require("drive")
local ui, game = require("ui"), require("game")
local function sees(text) return drive.textAt(text, true) end
local function glide(x, y) local w, h = ui.size() drive.input(string.format("GLIDE %.4f %.4f", x / w, y / h)) end
local function glideTo(text) local r = sees(text) if r then glide(r.x + r.w / 2, r.y + r.h / 2) end return r end
local function mark(name) return { "mark " .. name, function() drive.log("CLIP %s", name) return true end } end
local function pause(s) return { "wait", function(t) return t >= s end, s + 5 } end
local function timeline(part) -- (its place as in bar.lua)
    return { "timeline " .. part, function(t)
        if t == 0 then
            local w, h = ui.size()
            glide((w - 1180) / 2 + 24 + (1180 - 48) * part, h - 154 - 24 + 58)
        end
        return t >= 4.5
    end }
end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 7 end },
    mark("menu start"),
    { "open", function(t) if t == 0 then drive.input("REALKEY F9") end return sees(" islands") end },
    pause(1.5),
    { "the run", function(t) if t == 0 then glideTo(" islands") end return sees("Island 8  ") end },
    pause(1.5),
    { "island 8", function(t) if t == 0 then glideTo("Island 8  ") end return game.inReplay() and sees("Previous") end },
    mark("bar start"),
    pause(4),
    timeline(0.5), timeline(0.15), timeline(0.35),
    { "slower", function(t) if t == 0 then local b = drive.textAt("-") glide(b.x + 22, b.y + 20) end return t >= 3 end },
    { "slower still", function(t) if t == 0 then local b = drive.textAt("-") glide(b.x + 22, b.y + 20) end return t >= 4 end },
    { "pause", function(t) if t == 0 then drive.clickText("Pause") end return t >= 3 end },
    mark("bar end"),
    { "done", function() return drive.check(game.inReplay(), "filmed") or true end },
}
