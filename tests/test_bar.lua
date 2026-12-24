-- The controls bar when the game has no player for a moment: nothing may be drawn then.
local player, drawn = nil, 0
local loaded = { "game", "ui", "log", "player", "camera", "playback", "menu", "bar" }
local before = {}
for _, name in ipairs(loaded) do before[name] = package.loaded[name] end
local step
LoopInGameThreadWithDelay = function(_, fn) step = fn end
package.loaded.game = { keyDown = function() return false end, controller = function() return player end, inReplay = function() return false end }
package.loaded.ui = {
    size = function() assert(player, "asked for the screen's size without a player") return 1920, 1080 end,
    screen = function() assert(player, "made a screen without a player") return {} end,
    box = function() end, label = function() end, hide = function() end,
    show = function() drawn = drawn + 1 end,
}
package.loaded.log = { guarded = function(_, fn) return fn end }
package.loaded.player = { hasWorld = function() return false end, opening = function() return true end }
package.loaded.camera, package.loaded.playback, package.loaded.menu, package.loaded.bar = {}, {}, {}, nil
local ok, err = pcall(function()
    local bar = require("bar")
    bar.start()
    step()
    assert(drawn == 0, "drawn without a player")
    bar.stop()
    player = { IsInputKeyDown = function() return false end, WasInputKeyJustPressed = function() return false end }
    FName = FName or function(s) return s end
    bar.start()
    assert(drawn == 1, "the cover is shown once there is a player")
end)
for _, name in ipairs(loaded) do package.loaded[name] = before[name] end
LoopInGameThreadWithDelay = nil
if not ok then error(err, 0) end
