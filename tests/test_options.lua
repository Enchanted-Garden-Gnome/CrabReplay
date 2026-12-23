-- Choosing a key on the settings page: which presses count, and what they do.
local loaded = { "game", "ui", "options" }
local before = {}
for _, name in ipairs(loaded) do before[name] = package.loaded[name] end
local held = {}
package.loaded.game = { controller = function() return {} end, keyDown = function(_, name) return held[name] or false end }
package.loaded.ui, package.loaded.options = {}, nil
local settings = require("settings")
local options = require("options")
for _, name in ipairs(loaded) do package.loaded[name] = before[name] end
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end
local function press(name) held = {} options.listen() held = { [name] = true } return options.listen() end

settings.read(nil)
eq(press("P"), nil) eq(options.busy(), false) -- nothing is being chosen

held = { W = true } -- still held when the button is clicked
options.actions.key("pause")
eq(options.waiting(), true)
eq(options.listen(), nil) eq(options.listen(), nil) -- (it does not count)
eq(settings.get("pause"), "SpaceBar")
eq(press("P"), "changed")
eq(settings.get("pause"), "P") eq(options.waiting(), false) eq(options.busy(), true)

options.actions.key("key")
eq(press("LeftShift"), "refused") eq(options.waiting(), true) eq(settings.get("key"), "F9")
eq(press("F10"), "changed") eq(settings.get("key"), "F10")

options.actions.key("hide")
eq(options.cancel(), true) eq(options.cancel(), false)
eq(press("K"), nil) eq(settings.get("hide"), "H")

options.actions.key("hide") options.actions.key("hide") eq(options.waiting(), false) -- the same button again
options.actions.key("hide") eq(options.actions.fasterBy("flySpeed"), true) eq(options.waiting(), false)
settings.read(nil)
