-- Draws the trailer's texts in the game's own fonts, white over black and over white, four on a picture
-- (trailer/text.py makes see-through pictures of them). LINES: the path of trailer/text/lines.txt.
local drive, ui = require("drive"), require("ui")
local lines = {}
for line in io.lines(drive.options.LINES) do
    local font, size, text = line:match("^(%a+)|(%d+)|(.-)%s*$")
    if font then lines[#lines + 1] = { font = font, size = tonumber(size), text = text } end
end
local PER, BAND = 4, 200 -- (the same in text.py)
local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end } }
for page = 1, math.ceil(#lines / PER) do
    for _, bg in ipairs{ "black", "white" } do
        steps[#steps + 1] = { page .. bg, function(t)
            if t == 0 then
                local s = ui.screen("text")
                local c = bg == "black" and 0 or 1
                ui.box(s, { R = c, G = c, B = c, A = 1 }, -50, -50, 2100, 1250)
                for i = 1, PER do
                    local l = lines[(page - 1) * PER + i]
                    if l then ui.label(s, 40, 150 + (i - 1) * BAND, 1860, BAND, l.size, { R = 1, G = 1, B = 1, A = 1 }, l.text, l.font) end
                end
                ui.show(s, 5000)
            elseif t == 1 then drive.shot(string.format("text_%d_%s", page, bg)) end
            return t >= 4
        end }
    end
end
steps[#steps + 1] = { "done", function() return drive.check(true, "drawn") end }
drive.run(steps)
