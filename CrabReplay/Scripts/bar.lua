--[[
    The controls while watching a replay: a bar at the bottom of the screen, its keys, and a cover over the picture
    while an island loads. Dragging on the timeline shows each moment with stand-ins or without bullets (see player.lua);
    letting go is a whole jump, which a still of the last picture hides.
    bar.start() when a replay opens, bar.stop() back in the lobby.

    A new island is a new world, and the screens of the old one go with it: then they are built again.
--]]
local game = require("game")
local ui = require("ui")
local log = require("log")
local player = require("player")
local camera = require("camera")
local playback = require("playback")
local menu = require("menu")
local settings = require("settings")
local keyNames = require("keys")
local bar = {}

local WIDTH, HEIGHT, PAD, BOTTOM = 1180, 154, 24, 24
local BAR_LAYER, COVER_LAYER = 110, 105
local SKIP = 5 -- seconds, with Left and Right

local on, looping = false, false
local hidden = false -- the H key
local screen         -- { parts of the bar }; nil: to be built
local cover          -- the text on the cover, nil while there is none, false while that is unknown
local still = false  -- is a still of the picture up, to hide a jump? nil while that is unknown
local drag           -- "held" while the mouse drags on the timeline, "let go" until its last moment is there
local tagTime = 0

local function corner()
    local width, height = ui.size()
    return (width - WIDTH) / 2, height - HEIGHT - BOTTOM
end

-- Where the timeline is, in layout units.
function bar.timeline()
    local x, y = corner()
    return { x = x + PAD, y = y + 50, w = WIDTH - 2 * PAD, h = 16 }
end

-- Puts a still of the picture over it, until the next jump is done.
local function freeze()
    local targets = camera.picture()
    if not targets then return end -- (then the cover hides the jump)
    ui.hide("still")
    local s = ui.screen("still")
    local width, height = ui.size()
    for i, target in ipairs(targets) do ui.target(s, target, 0, 0, width, height, i == 1 and 1 or 0.5) end
    ui.show(s, COVER_LAYER)
    still = true
end
local function thaw()
    if still ~= false then ui.hide("still") end
    still = false
end

local actions = {}
function actions.previous() player.previousClip() end
function actions.next() if player.index() < player.count() then player.nextClip() end end
function actions.pause() player.pause(not player.paused()) end
function actions.slower() player.speed(playback.slower(player.speed())) end
function actions.faster() player.speed(playback.faster(player.speed())) end
function actions.camera() camera.toggle() end
function actions.back() freeze() player.jump(player.position() - SKIP) end
function actions.forward() freeze() player.jump(player.position() + SKIP) end

-- The crab's name tag follows H; a jump makes a new crab, so this is repeated.
local function hideName(hide)
    local crab = game.replayCrab()
    local tag = crab and crab.PlayerNameWC
    local widget = game.valid(tag) and tag:GetUserWidgetObject()
    if game.valid(widget) then widget:SetRenderOpacity(hide and 0 or 1) end -- (works while paused, too)
end

function actions.hide()
    hidden = not hidden
    hideName(hidden)
    camera.showMouse(not hidden)
end

local KEYS = { "pause", "slower", "faster", "back", "forward", "camera", "hide" } -- (which key each has is in the settings)
local ALWAYS = { slower = true, faster = true, camera = true, hide = true, pause = true } -- also during a jump
local wasDown = {}
-- Was the key pressed since the last call? ("Just pressed" alone lasts one frame, and this can miss a frame.)
local function pressed(pc, name)
    local down = game.keyDown(pc, name)
    local new = not wasDown[name] and down
    wasDown[name] = down
    return new
end

-- The line that says what the keys do.
function bar.hint()
    local function key(control) return keyNames.label(settings.get(control)) end
    return string.format("%s pause   %s %s speed   %s %s 5 s   %s camera   %s hide this   Esc leave   "
        .. "Right mouse button turn   %s %s %s %s %s %s fly   Wheel distance", key("pause"), key("slower"), key("faster"),
        key("back"), key("forward"), key("camera"), key("hide"), key("flyForward"), key("flyLeft"), key("flyBack"),
        key("flyRight"), key("flyDown"), key("flyUp"))
end

local function build()
    local s = ui.screen("bar")
    local x, y = corner()
    local left, inner, row = x + PAD, WIDTH - 2 * PAD, y + 78
    ui.box(s, ui.PANEL, x, y, WIDTH, HEIGHT)
    local clip = player.clip()
    ui.label(s, left, y + 12, inner - 200, 30, 19, ui.TEXT, string.format("Island %d  %s", clip.island, menu.place(clip)))
    screen = { s = s, buttons = {}, shown = true }
    screen.time = ui.label(s, left + inner - 130, y + 14, 130, 28, 17, ui.TEXT, "", "title")
    screen.track = bar.timeline()
    local t = screen.track
    ui.box(s, ui.TRACK, t.x, t.y, t.w, t.h)
    screen.fill = ui.box(s, ui.FILL, t.x, t.y, 1, t.h)
    if clip.saved then -- the moment at which the run was saved
        local at = t.w * math.min(1, clip.saved / math.max(clip.length or 0, 0.1))
        ui.box(s, ui.SAVED, t.x + math.min(at, t.w - 2) - 2, t.y - 6, 4, t.h + 12)
        ui.label(s, left + inner - 390, y + 17, 250, 26, 14, ui.SAVED, menu.savedText(clip))
    end
    local at = left
    local function button(width, text, action)
        local b = ui.button(s, at, row, width, 40, 16, text, action)
        screen.buttons[#screen.buttons + 1] = b
        at = at + width + 8
        return b
    end
    button(130, "Previous", "previous")
    screen.pause = button(110, "Pause", "pause")
    screen.next = button(110, "Next", "next")
    at = at + 40
    button(44, "-", "slower")
    screen.speed = ui.label(s, at, row, 90, 40, 17, ui.TEXT, "", "title", true)
    at = at + 98
    button(44, "+", "faster")
    at = left + inner - 230
    screen.camera = button(230, "", "camera")
    ui.label(s, left, y + 124, inner, 22, 12, ui.DIM, bar.hint(), "text", true)
    ui.show(s, BAR_LAYER)
end

local function refresh()
    if hidden == screen.shown then
        screen.shown = not hidden
        ui.setVisible(screen.s, screen.shown)
    end
    if hidden then return end
    local position, length = player.position(), player.length()
    ui.set(screen.time, playback.clock(position) .. " / " .. playback.clock(length))
    ui.set(screen.pause.label, player.paused() and "Play" or "Pause")
    ui.set(screen.speed, string.format("%gx", player.speed()))
    ui.set(screen.camera.label, "Camera: " .. camera.mode())
    ui.enable(screen.next, player.index() < player.count())
    local width = math.max(1, math.floor(screen.track.w * math.min(1, position / math.max(length, 0.1))))
    if width ~= screen.filled then
        screen.filled = width
        screen.fill.slot:SetSize({ X = width, Y = screen.track.h })
    end
end

-- text: what the cover says, or nil for no cover.
local function setCover(text)
    if text == cover or not game.controller() then return end -- (nothing can be drawn without a player)
    cover = text
    ui.hide("cover")
    if not text then return end
    local s = ui.screen("cover")
    local width, height = ui.size()
    ui.box(s, ui.COVER, 0, 0, width, height)
    ui.label(s, 0, height / 2 - 30, width, 60, 28, ui.TEXT, text, "title", true)
    ui.show(s, COVER_LAYER)
end

local function act(action)
    if ALWAYS[action] or not player.busy() then actions[action]() end
end

-- A press on the timeline and what follows it.
local function dragging(pc, clicked)
    local x, y = ui.mouse()
    local t = screen.track
    if clicked and not player.busy() and ui.inside({ x = t.x, y = t.y - 6, w = t.w, h = t.h + 12 }, x, y) then drag = "held" end
    if not drag then return end
    if drag == "held" then
        if x then player.preview(playback.timeAt(x, t.x, t.w, player.length())) end
        if hidden or not game.keyDown(pc, "LeftMouseButton") then drag = "let go" end
    end
    if drag == "let go" and player.previewed() then
        drag = nil
        freeze()
        player.letGo()
    end
end

local function input(pc)
    for _, action in ipairs(KEYS) do if pressed(pc, settings.get(action)) then act(action) end end
    if drag then return dragging(pc) end
    if hidden then return end
    local b = ui.hit(screen.buttons)
    if not pressed(pc, "LeftMouseButton") then return end
    if b then return act(b.action) end
    dragging(pc, true)
end

local function step()
    if not on then return end
    local pc = game.controller()
    if pc and pressed(pc, "Escape") then return player.close() end
    if not player.hasWorld() or not game.inReplay() then
        -- (gone with the old world, or about to be; but this can also pass while the cover is still up, so it is not nil)
        screen, cover, still = nil, false, nil
        if not player.hasWorld() then drag = nil end
        return
    end
    if not pc then return end
    if not screen then build() end
    if not player.busy() then thaw() end
    setCover(player.opening() and "Loading..." or player.busy() and not still and not drag and "Jumping..." or nil)
    refresh()
    if hidden and os.clock() - tagTime > 0.1 then
        tagTime = os.clock()
        hideName(true)
    end
    input(pc)
    local x, y = corner()
    camera.freeCursor(drag ~= nil or not hidden and ui.inside({ x = x, y = y, w = WIDTH, h = HEIGHT }, ui.mouse()))
end

function bar.start()
    on, hidden, screen, cover, still, drag = true, false, nil, nil, false, nil
    setCover("Loading...") -- (still in the lobby)
    if not looping then
        looping = true
        LoopInGameThreadWithDelay(1, log.guarded("bar", step)) -- (1 ms: every frame, or key presses would be missed)
    end
end

function bar.stop()
    on, screen, cover = false, nil, nil
    ui.hide("bar")
    ui.hide("cover")
    ui.hide("still")
end

return bar
