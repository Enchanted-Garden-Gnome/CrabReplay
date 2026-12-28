--[[
    Building screens with the game's UI system (UMG) from Lua, in the game's own fonts. UE4SS notes:
      - struct fields (fonts, layout data) are written one by one, before the screen is shown;
      - text gets its colour from a Border around it;
      - a Border ignores content alignment set from Lua, so centred content sits in an Overlay.

    Positions are in layout units: the screen is about 1920x1080 of them, whatever the window's size (see ui.size).
    Buttons are found by the mouse's position (ui.hit), as the game often keeps the mouse for itself. Do not touch
    a screen's parts after a change of map: the screen is gone then (see game.lua about kept objects).
--]]
local game = require("game")
local ui = {}

local PREFIX = "CrabReplay_"
local COLLAPSED, SELF_HIT_TEST_INVISIBLE = 1, 4
local CENTER = 2

-- UMG takes linear colours; these are sRGB hex like "ef4444".
local function hex(code, alpha)
    local function channel(i)
        local c = tonumber(code:sub(i, i + 1), 16) / 255
        return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
    end
    return { R = channel(1), G = channel(3), B = channel(5), A = alpha or 1 }
end

ui.hex = hex

ui.CLEAR = { R = 0, G = 0, B = 0, A = 0 }
ui.PANEL, ui.CARD, ui.COVER = hex("12151c", 0.95), hex("1b202b"), hex("0b0d12")
ui.BUTTON, ui.HOVER, ui.OFF = hex("34405c"), hex("465680"), hex("20242e")
ui.RED, ui.RED_HOVER = hex("a83a3a"), hex("ef4444")
ui.GO, ui.GO_HOVER = hex("2f8f55"), hex("3fb36c")
ui.TRACK, ui.FILL = hex("34405c"), hex("ffc04d")
ui.SAVED = hex("ff6fb5") -- the moment at which a run was saved
ui.TEXT, ui.DIM, ui.WARN = hex("e8e8e8"), hex("9aa3b5"), hex("ff8c8c")

local FONTS = { title = "/Game/UI/Font/Chunky_Font.Chunky_Font", text = "/Game/UI/Font/Bold_Font.Bold_Font" }
local counter = 0

local function new(class, outer, name)
    counter = counter + 1
    return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer, FName(PREFIX .. (name or class) .. "_" .. counter))
end

local function layout() return StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary") end

-- The screen's width and height in layout units.
function ui.size()
    local pc = game.controller()
    local size, scale = layout():GetViewportSize(pc), layout():GetViewportScale(pc)
    if scale <= 0 or size.X <= 0 then return 1920, 1080 end
    return size.X / scale, size.Y / scale
end

-- A screen by this name, not shown yet. It replaces one of the same name.
function ui.screen(name)
    ui.hide(name)
    local widget = new("UserWidget", game.controller(), name)
    local tree = new("WidgetTree", widget)
    widget.WidgetTree = tree
    local canvas = new("CanvasPanel", tree)
    tree.RootWidget = canvas
    return { widget = widget, tree = tree, canvas = canvas }
end

function ui.show(screen, layer)
    screen.widget:SetVisibility(SELF_HIT_TEST_INVISIBLE)
    screen.widget:AddToViewport(layer)
end

-- Hides a screen for a while, or shows it again.
function ui.setVisible(screen, visible) screen.widget:SetVisibility(visible and SELF_HIT_TEST_INVISIBLE or COLLAPSED) end

-- The screens with this name that are on display, searched anew each time.
local function find(name)
    local prefix, list = PREFIX .. name .. "_", {}
    for _, w in ipairs(FindAllOf("UserWidget") or {}) do
        if w:IsValid() and w:GetFName():ToString():sub(1, #prefix) == prefix and w:IsInViewport() then list[#list + 1] = w end
    end
    return list
end

function ui.shown(name) return #find(name) > 0 end
function ui.hide(name) for _, w in ipairs(find(name)) do w:RemoveFromParent() end end

-- Puts a widget on the screen: x, y is its top left corner. Returns its slot, to move or resize it later.
function ui.place(screen, widget, x, y, w, h)
    local slot = screen.canvas:AddChildToCanvas(widget)
    local data = slot.LayoutData
    data.Anchors.Minimum.X, data.Anchors.Minimum.Y = 0, 0
    data.Anchors.Maximum.X, data.Anchors.Maximum.Y = 0, 0
    data.Alignment.X, data.Alignment.Y = 0, 0
    data.Offsets.Left, data.Offsets.Top = x, y
    data.Offsets.Right, data.Offsets.Bottom = w, h
    return slot
end

local function box(tree, color, padX, padY, content)
    local border = new("Border", tree)
    border:SetBrushColor(color)
    border:SetPadding({ Left = padX, Top = padY, Right = padX, Bottom = padY })
    if content then border:SetContent(content) end
    return border
end

-- A plain coloured rectangle.
function ui.box(screen, color, x, y, w, h)
    local frame = box(screen.tree, color, 0, 0)
    return { frame = frame, slot = ui.place(screen, frame, x, y, w, h) }
end

local function text(tree, size, color, content, font)
    local block = new("TextBlock", tree)
    local f = StaticFindObject(FONTS[font or "title"])
    if f:IsValid() then block.Font.FontObject = f end
    block.Font.Size = size
    block:SetText(FText(content or ""))
    local frame = box(tree, ui.CLEAR, 0, 0, block)
    frame:SetContentColorAndOpacity(color)
    return { frame = frame, text = block, shown = content }
end

-- A picture of the game, e.g. an item's icon; nothing if there is none.
function ui.image(screen, texture, x, y, w, h, tint)
    if not game.valid(texture) then return end
    local image = new("Image", screen.tree)
    image:SetBrushFromTexture(texture, false)
    if tint then image:SetColorAndOpacity(tint) end
    ui.place(screen, image, x, y, w, h)
end

-- A render target, e.g. from camera.picture().
function ui.target(screen, target, x, y, w, h, opacity)
    local image = new("Image", screen.tree)
    image:SetBrushResourceObject(target)
    image:SetOpacity(opacity)
    ui.place(screen, image, x, y, w, h)
end

function ui.move(part, x, y) part.slot:SetPosition({ X = x, Y = y }) end

local function centred(tree, content)
    local middle = new("Overlay", tree)
    local slot = middle:AddChildToOverlay(content)
    slot:SetHorizontalAlignment(CENTER)
    slot:SetVerticalAlignment(CENTER)
    return middle
end

-- A line of text; font "title" (default) or "text"; centre: in the middle of its rectangle, not at the left.
function ui.label(screen, x, y, w, h, size, color, content, font, centre)
    local l = text(screen.tree, size, color, content, font)
    ui.place(screen, centre and centred(screen.tree, l.frame) or l.frame, x, y, w, h)
    return l
end

function ui.set(label, content, color)
    if label.shown ~= content then
        label.shown = content
        label.text:SetText(FText(content))
    end
    if color then label.frame:SetContentColorAndOpacity(color) end
end

local function paint(b) b.frame:SetBrushColor(not b.on and ui.OFF or b.hovered and b.hover or b.color) end

-- A button: action = what ui.hit gives back. Colours are optional.
function ui.button(screen, x, y, w, h, size, content, action, color, hover)
    local l = text(screen.tree, size, ui.TEXT, content)
    local frame = box(screen.tree, color or ui.BUTTON, 6, 4, centred(screen.tree, l.frame))
    ui.place(screen, frame, x, y, w, h)
    return { frame = frame, label = l, color = color or ui.BUTTON, hover = hover or ui.HOVER, on = true, action = action,
        x = x, y = y, w = w, h = h }
end

function ui.enable(b, on)
    if b.on == on then return end
    b.on = on
    b.label.frame:SetContentColorAndOpacity(on and ui.TEXT or ui.DIM)
    paint(b)
end

-- The mouse in layout units, or nil.
function ui.mouse()
    local pc = game.controller()
    local m = pc and layout():GetMousePositionOnViewport(pc)
    if m then return m.X, m.Y end
end

function ui.inside(r, x, y) return x ~= nil and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h end

-- The working button under the mouse, or nil; also lights it up.
function ui.hit(buttons)
    local x, y = ui.mouse()
    local found
    for _, b in ipairs(buttons) do
        local hovered = ui.inside(b, x, y)
        if hovered ~= (b.hovered or false) then
            b.hovered = hovered
            paint(b)
        end
        if hovered and b.on then found = b end
    end
    return found
end

return ui
