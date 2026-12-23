-- The player's settings. They are kept in settings.txt (one name = value per line) and changed in the menu, or by
-- hand while the game is closed. Anything missing or wrong gives the default.
local keys = require("keys")
local settings = {}

-- The controls while watching a replay, in the order of the settings page.
settings.CONTROLS = {
    { name = "pause", text = "Pause and play", key = "SpaceBar" }, { name = "slower", text = "Replay slower", key = "Comma" },
    { name = "faster", text = "Replay faster", key = "Period" }, { name = "back", text = "Back 5 seconds", key = "Left" },
    { name = "forward", text = "Forward 5 seconds", key = "Right" }, { name = "camera", text = "Follow or fly", key = "C" },
    { name = "hide", text = "Hide the controls", key = "H" },
    { name = "flyForward", text = "Fly forward", key = "W" }, { name = "flyLeft", text = "Fly left", key = "A" },
    { name = "flyBack", text = "Fly back", key = "S" }, { name = "flyRight", text = "Fly right", key = "D" },
    { name = "flyUp", text = "Fly up", key = "E" }, { name = "flyDown", text = "Fly down", key = "Q" },
    { name = "flyFaster", text = "Fly faster", key = "LeftShift" },
}

local PERCENT = { 25, 50, 75, 100, 125, 150, 200, 300, 400 }
local CHOICES = { record = { 0, 1 }, snapshotsPerSecond = { 8, 15, 30 }, turnSpeed = PERCENT, flySpeed = PERCENT }

-- What the file says, in this order: { name, default, comment }
local FILE = {
    { "record", 1, "Record every run (1) or not (0)." },
    { "snapshotsPerSecond", 30, "How often a second movement is stored: 30, 15 or 8. Less makes smaller files, but looks less smooth. Every shot is always recorded." },
    { "key", "F9", "The key that saves the current run; pressed again, or in the lobby, it opens the menu." },
    { "turnSpeed", 100, "How fast the replay camera turns and flies, in percent (25 to 400)." },
    { "flySpeed", 100 },
}
for i, c in ipairs(settings.CONTROLS) do FILE[#FILE + 1] = { c.name, c.key, i == 1 and "The keys while watching a replay." or nil } end

local control = {}
for _, c in ipairs(settings.CONTROLS) do control[c.name] = true end
local values = {}

local function nearest(choices, n)
    local best = 1
    for i, c in ipairs(choices) do if math.abs(c - n) < math.abs(choices[best] - n) then best = i end end
    return choices[best], best
end

-- Can this key be used for that? (The main key is heard by UE4SS.)
local function fits(name, key) return key ~= nil and (name ~= "key" or keys.ue4ss(key) ~= nil) end

-- text: the file's text, or nil
function settings.read(text)
    for _, f in ipairs(FILE) do values[f[1]] = f[2] end
    for line in (text or ""):gmatch("[^\r\n]+") do
        local name, value = line:match("^%s*(%w+)%s*=%s*(%S+)%s*$")
        if name == "key" or control[name] then
            local key = keys.find(value)
            if fits(name, key) then values[name] = key end
        elseif CHOICES[name] and tonumber(value) then
            values[name] = nearest(CHOICES[name], tonumber(value))
        end
    end
end

-- The text for the file.
function settings.text()
    local out = { "# Crab Replay settings. You can change them in the game, too: Settings in the replay menu.",
        "# Close the game before changing them here." }
    for _, f in ipairs(FILE) do
        if f[3] then out[#out + 1] = "\n# " .. f[3] end
        out[#out + 1] = f[1] .. " = " .. tostring(values[f[1]])
    end
    return table.concat(out, "\n") .. "\n"
end

-- Reads the file, and makes it on the first start (it does not come with the mod, so that an update keeps the player's).
-- read(): its text; nil if there is none; nil, why if it cannot be read now. write(text): did it work?
function settings.load(read, write)
    local text, why = read()
    settings.read(text)
    return text ~= nil or why ~= nil or write(settings.text())
end

function settings.get(name) return values[name] end
function settings.set(name, value) values[name] = value end

function settings.names()
    local list = {}
    for i, f in ipairs(FILE) do list[i] = f[1] end
    return list
end

-- The next higher (1) or lower (-1) choice.
function settings.step(name, by)
    local choices = CHOICES[name]
    local _, at = nearest(choices, values[name])
    values[name] = choices[math.max(1, math.min(#choices, at + by))]
end

-- Another key for a control, or for "key". A key that another control has is swapped. False: it cannot be used for that.
function settings.rebind(name, key)
    if not fits(name, key) then return false end
    if control[name] then
        for other in pairs(control) do if values[other] == key then values[other] = values[name] end end
    end
    values[name] = key
    return true
end

-- The defaults again; recording stays on or off.
function settings.reset()
    local record = values.record
    settings.read(nil)
    values.record = record
end

return settings
