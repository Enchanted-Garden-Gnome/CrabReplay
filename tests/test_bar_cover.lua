-- The cover over a jump goes away even when the game does not look like a replay for a moment in between.
local loaded = { "game", "ui", "log", "player", "camera", "playback", "menu", "bar" }
local before = {}
for _, name in ipairs(loaded) do before[name] = package.loaded[name] end
local step
local covered, inReplay, busy = false, true, true
local pc = { IsInputKeyDown = function() return false end, WasInputKeyJustPressed = function() return false end }
local function nothing() end
FName = FName or function(s) return s end
LoopInGameThreadWithDelay = function(_, fn) step = fn end
package.loaded.game = { controller = function() return pc end, inReplay = function() return inReplay end, key = function(name) return name end }
require("settings").read(nil)
package.loaded.ui = setmetatable({
    size = function() return 1920, 1080 end,
    screen = function(name) return { name = name } end,
    show = function(s) if s.name == "cover" then covered = true end end,
    hide = function(name) if name == "cover" then covered = false end end,
    label = function() return {} end,
    box = function() return { slot = { SetSize = nothing } } end,
    button = function(_, x, y, w, h, _, _, action) return { x = x, y = y, w = w, h = h, action = action, label = {} } end,
}, { __index = function() return nothing end })
package.loaded.log = { guarded = function(_, fn) return fn end }
package.loaded.player = {
    hasWorld = function() return true end, loading = function() return false end, busy = function() return busy end,
    clip = function() return { island = 1 } end, position = function() return 0 end, length = function() return 10 end,
    paused = function() return false end, speed = function() return 1 end, index = function() return 1 end, count = function() return 1 end,
}
package.loaded.camera = { mode = function() return "follow" end }
package.loaded.playback = { clock = function() return "" end }
package.loaded.menu, package.loaded.bar = { place = function() return "" end }, nil
local ok, err = pcall(function()
    local bar = require("bar")
    bar.start()
    step()
    assert(covered, "covered while jumping")
    inReplay = false
    step()
    inReplay, busy = true, false
    step()
    assert(not covered, "the cover is gone after the jump")
    bar.stop()
end)
for _, name in ipairs(loaded) do package.loaded[name] = before[name] end
LoopInGameThreadWithDelay = nil
if not ok then error(err, 0) end
