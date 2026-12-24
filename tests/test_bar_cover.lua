-- The cover over a jump goes away even when the game does not look like a replay for a moment in between. Dragging on
-- the timeline shows previews, and a still hides the jump after letting go.
local loaded = { "game", "ui", "log", "player", "camera", "playback", "menu", "bar" }
local before = {}
for _, name in ipairs(loaded) do before[name] = package.loaded[name] end
local step
local up, inReplay, busy, held, mouse, calls, picture = {}, true, true, false, 0, {}, nil
local pc = { IsInputKeyDown = function() return false end, WasInputKeyJustPressed = function() return false end }
local function nothing() end
FName = FName or function(s) return s end
LoopInGameThreadWithDelay = function(_, fn) step = fn end
package.loaded.game = { controller = function() return pc end, inReplay = function() return inReplay end, key = function(name) return name end,
    keyDown = function(_, name) return name == "LeftMouseButton" and held end }
require("settings").read(nil)
package.loaded.ui = setmetatable({
    size = function() return 1920, 1080 end,
    screen = function(name) return { name = name } end,
    show = function(s) up[s.name] = true end,
    hide = function(name) up[name] = nil end,
    label = function() return {} end,
    box = function() return { slot = { SetSize = nothing } } end,
    button = function(_, x, y, w, h, _, _, action) return { x = x, y = y, w = w, h = h, action = action, label = {} } end,
}, { __index = function() return nothing end })
package.loaded.log = { guarded = function(_, fn) return fn end }
package.loaded.player = {
    hasWorld = function() return true end, opening = function() return false end, busy = function() return busy end,
    clip = function() return { island = 1 } end, position = function() return 0 end, length = function() return 10 end,
    paused = function() return false end, speed = function() return 1 end, index = function() return 1 end, count = function() return 1 end,
    preview = function(t) busy = true calls[#calls + 1] = string.format("preview %.0f", t) end,
    previewed = function() return picture end,
    letGo = function() calls[#calls + 1] = "let go" end,
}
package.loaded.camera = { mode = function() return "follow" end, picture = function() return { {}, {} } end,
    freeCursor = function(free) up.cursor = free or nil end }
package.loaded.playback = { clock = function() return "" end, timeAt = function(x, left, width, length) return (x - left) / width * length end }
package.loaded.menu, package.loaded.bar = { place = function() return "" end }, nil
local ok, err = pcall(function()
    local bar = require("bar")
    bar.start()
    step()
    assert(up.cover, "covered while jumping")
    inReplay = false
    step()
    inReplay, busy = true, false
    step()
    assert(not up.cover, "the cover is gone after the jump")

    local t = bar.timeline()
    package.loaded.ui.mouse = function() return t.x + t.w * mouse, t.y + 1 end
    package.loaded.ui.inside = function(r, x, y) return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h end
    step()
    assert(up.cursor, "the cursor is free over the controls, before the button is down")
    held, mouse = true, 0.2
    step()
    mouse, inReplay = 0.5, false
    step()
    inReplay = true
    step()
    assert(table.concat(calls, ", ") == "preview 2, preview 5", table.concat(calls, ", "))
    assert(not up.cover and not up.still, "nothing hides the previews")
    held = false
    step() step()
    assert(calls[#calls] ~= "let go", "it waits for the last preview")
    picture = true
    step()
    assert(calls[#calls] == "let go" and up.still, "then a still hides the jump")
    step()
    assert(up.still and not up.cover, "the still stays, without a cover")
    busy = false
    step()
    assert(not up.still and not up.cover, "all gone after the jump")
    local n = #calls
    step()
    assert(#calls == n, "and nothing more happens")
    bar.stop()
end)
for _, name in ipairs(loaded) do package.loaded[name] = before[name] end
LoopInGameThreadWithDelay = nil
if not ok then error(err, 0) end
