-- Settings: defaults, bad values in settings.txt, changing them, and writing them back.
local settings, keys = require("settings"), require("keys")
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end
local function get(text, name) settings.read(text) return settings.get(name) end

eq(get(nil, "record"), 1) eq(get(nil, "snapshotsPerSecond"), 30) eq(get(nil, "key"), "F9") -- no file
eq(get(nil, "pause"), "SpaceBar") eq(settings.get("flyFaster"), "LeftShift") eq(settings.get("turnSpeed"), 100)
eq(get("record = 0\nsnapshotsPerSecond = 15\nkey = F10\n", "record"), 0)
eq(settings.get("snapshotsPerSecond"), 15) eq(settings.get("key"), "F10")
eq(get("key=f10", "key"), "F10")
eq(get("key=PAGE_UP", "key"), "PageUp") -- UE4SS's name, as in the first version
eq(get("key=Banana", "key"), "F9")
eq(get("key=LeftShift", "key"), "F9") -- UE4SS cannot listen for it
eq(get("pause=p\nflyUp=nonsense", "pause"), "P") eq(settings.get("flyUp"), "E")
eq(get("snapshotsPerSecond=8", "snapshotsPerSecond"), 8) eq(get("snapshotsPerSecond=1", "snapshotsPerSecond"), 8)
eq(get("snapshotsPerSecond=22", "snapshotsPerSecond"), 15) eq(get("snapshotsPerSecond=900", "snapshotsPerSecond"), 30)
eq(get("record=yes", "record"), 1)
eq(get("# record=0\nnonsense\n\r\nother=5", "record"), 1)

-- another key for a control; one that another control has is swapped
settings.read(nil)
eq(settings.rebind("pause", "P"), true) eq(settings.get("pause"), "P")
eq(settings.rebind("camera", "H"), true) eq(settings.get("camera"), "H") eq(settings.get("hide"), "C")
eq(settings.rebind("camera", "H"), true) eq(settings.get("hide"), "C") -- (its own key again)
eq(settings.rebind("key", "C"), true) eq(settings.get("key"), "C") eq(settings.get("hide"), "C") -- not at the same time: no swap
eq(settings.rebind("key", "LeftShift"), false) eq(settings.get("key"), "C")
eq(settings.rebind("flyUp", "LeftShift"), true) eq(settings.get("flyFaster"), "E")

-- speeds go in steps and stop at the ends
settings.step("flySpeed", 1) eq(settings.get("flySpeed"), 125)
for _ = 1, 20 do settings.step("flySpeed", 1) end eq(settings.get("flySpeed"), 400)
for _ = 1, 20 do settings.step("flySpeed", -1) end eq(settings.get("flySpeed"), 25)

-- what is written reads back the same
settings.set("record", 0) settings.set("snapshotsPerSecond", 15)
local text, before = settings.text(), {}
for _, name in ipairs(settings.names()) do before[name] = settings.get(name) end
settings.read(nil) settings.read(text)
for name, value in pairs(before) do eq(settings.get(name), value) end

-- the defaults come back, but recording stays off
settings.reset()
eq(settings.get("record"), 0) eq(settings.get("pause"), "SpaceBar") eq(settings.get("flySpeed"), 100) eq(settings.get("key"), "F9")

-- every control has a key the settings page can offer
settings.read(nil)
for _, c in ipairs(settings.CONTROLS) do assert(keys.label(settings.get(c.name)), c.name) end
eq(keys.label("SpaceBar"), "Space") eq(keys.label("Comma"), "Comma") eq(keys.label("F9"), "F9")
eq(keys.find("Escape"), nil) eq(keys.find("LeftMouseButton"), nil)

-- the file is made on the first start, and only then: an update must not lose anything
local function load(text, why)
    local written
    settings.load(function() return text, why end, function(t) written = t return true end)
    return written
end
settings.set("record", 0)
local made = load(nil) settings.read(nil)
eq(made, settings.text()) eq(settings.get("record"), 1)
eq(load("record = 0\nkey = F10\n"), nil) eq(settings.get("record"), 0) eq(settings.get("key"), "F10")
eq(load(nil, "locked"), nil) eq(settings.get("record"), 1) -- (there is one, it just cannot be read now)
