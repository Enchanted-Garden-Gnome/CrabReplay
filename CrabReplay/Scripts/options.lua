--[[
    The settings page of the replay menu. menu.lua gives it a screen to draw on and passes on what was clicked;
    options.actions says whether something changed, so that it can be written to the file.

    To change a key: click it, then press the new one. options.listen() watches for it.
--]]
local game = require("game")
local ui = require("ui")
local settings = require("settings")
local keys = require("keys")
local options = {}

local AFTER = 0.3 -- seconds: UE4SS reports the key that was just chosen a moment later, too

local waiting         -- the setting that gets the next key pressed, or nil
local down            -- the keys that were down at the last look
local chosenAt = -1
local message         -- instead of the usual hint

local QUALITY = { { 30, "High" }, { 15, "Medium" }, { 8, "Low" } }

-- kit = { screen, button(...) (see ui.button), left, y (the page's top left corner), inner (its width) }
function options.draw(kit)
    local screen, button, left, y, inner = kit.screen, kit.button, kit.left, kit.y, kit.inner
    ui.label(screen, left, y + 26, inner - 340, 44, 28, ui.TEXT, "Settings")
    button(left + inner - 330, y + 26, 200, 46, 17, "Reset all", { "reset" })
    button(left + inner - 120, y + 26, 120, 46, 17, "Back", { "back" })

    local function key(x, rowY, name)
        local mine = waiting == name
        button(x, rowY, 200, 40, 16, mine and "Press a key..." or keys.label(settings.get(name)), { "key", name },
            mine and ui.GO or nil, mine and ui.GO_HOVER or nil)
    end
    local function label(x, rowY, text) ui.label(screen, x, rowY + 8, 320, 30, 17, ui.TEXT, text) end
    local at, value = y + 98, left + 340

    label(left, at, "Save run / open menu")
    key(value, at, "key")
    label(left, at + 48, "Replay fidelity")
    for i, q in ipairs(QUALITY) do
        local mine = settings.get("snapshotsPerSecond") == q[1]
        button(value + (i - 1) * 108, at + 48, 100, 40, 16, q[2], { "quality", q[1] }, mine and ui.GO or nil, mine and ui.GO_HOVER or nil)
    end
    ui.label(screen, value + 332, at + 60, 252, 26, 13, ui.DIM, "Low: small files, less smooth", "text")
    for i, s in ipairs{ { "turnSpeed", "Camera turn speed" }, { "flySpeed", "Flying speed" } } do
        local rowY = at + 48 * (i + 1)
        label(left, rowY, s[2])
        button(value, rowY, 50, 40, 18, "-", { "slowerBy", s[1] })
        ui.label(screen, value + 54, rowY, 92, 40, 17, ui.TEXT, settings.get(s[1]) .. "%", "title", true)
        button(value + 150, rowY, 50, 40, 18, "+", { "fasterBy", s[1] })
    end

    at = at + 206
    ui.label(screen, left, at, inner, 28, 15, ui.DIM, "While watching a replay", "text")
    for i, c in ipairs(settings.CONTROLS) do
        local column, row = (i - 1) // 7, (i - 1) % 7
        local x, rowY = left + column * (inner / 2 + 6), at + 30 + row * 48
        ui.label(screen, x, rowY + 8, 230, 30, 17, ui.TEXT, c.text)
        key(x + 236, rowY, c.name)
    end
    ui.label(screen, left, y + 726, inner, 30, 14, message and ui.WARN or ui.DIM, message
        or waiting and "Press the new key, or Esc to keep the old one."
        or "Esc closes this. Other mods may use the same keys; this page cannot see that.", "text", true)
end

local function stop() waiting, down, message = nil, nil, nil end

-- Each returns true if a setting was changed.
options.actions = {}
function options.actions.key(name)
    local again = waiting == name
    stop()
    if not again then waiting = name end
end
function options.actions.quality(hz) stop() settings.set("snapshotsPerSecond", hz) return true end
function options.actions.slowerBy(name) stop() settings.step(name, -1) return true end
function options.actions.fasterBy(name) stop() settings.step(name, 1) return true end
function options.actions.reset() stop() settings.reset() return true end

function options.waiting() return waiting ~= nil end

-- Is a key being chosen, or was one just now? Then it must not do anything else.
function options.busy() return waiting ~= nil or os.clock() - chosenAt < AFTER end

-- Stops waiting for a key; returns whether it was.
function options.cancel()
    local was = waiting ~= nil
    stop()
    return was
end

-- Call every frame while waiting. Returns "changed" when a key was chosen, "refused" if that one cannot be used.
function options.listen()
    local pc = waiting and game.controller()
    if not pc then return end
    local before, new = down, nil
    down = {}
    for _, k in ipairs(keys.all()) do
        down[k.name] = game.keyDown(pc, k.name)
        if before and down[k.name] and not before[k.name] then new = k.name end
    end
    if not new then return end
    if not settings.rebind(waiting, new) then
        message = keys.label(new) .. " cannot be used for this. Press another key, or Esc."
        return "refused"
    end
    stop()
    chosenAt = os.clock()
    return "changed"
end

return options
