--[[
    Buttons in the game's own menus. In the pause menu (in a run and in the lobby) they are added behind the game's
    own buttons and look like them; nothing of the game's is moved or changed. The end screen has no list of buttons
    to add to, so there they are drawn on top, at the bottom in the middle, where it is empty.

    The game makes its pause menu anew each time, so one on screen without our buttons gets them. What a press does is
    found by asking which button is under the mouse when it is clicked.

    Items are { { text, off = cannot be pressed, act = function(menu) }, ... }.
--]]
local game = require("game")
local ui = require("ui")
local log = require("log")
local buttons = {}

local NAME = "CrabReplayButton_"
local COLLAPSED = 1

local counter = 0
local broken = false -- the pause menu could not be changed: not tried again

local function new(class, outer)
    counter = counter + 1
    return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer, FName(NAME .. counter))
end

-- The first text inside a widget.
local function textIn(widget)
    if not game.valid(widget) then return nil end
    if widget:IsA("/Script/UMG.TextBlock") then return widget end
    if not widget:IsA("/Script/UMG.PanelWidget") then return nil end
    for i = 0, widget:GetChildrenCount() - 1 do
        local found = textIn(widget:GetChildAt(i))
        if found then return found end
    end
end

-- Our buttons in this container, in order.
local function ours(container)
    local list = {}
    for i = 0, container:GetChildrenCount() - 1 do
        local child = container:GetChildAt(i)
        if game.valid(child) and child:GetFName():ToString():find(NAME, 1, true) == 1 then list[#list + 1] = child end
    end
    return list
end

local function copySlot(from, to)
    if from:GetClass():GetAddress() ~= to:GetClass():GetAddress() then return end
    local p = from.Padding
    to:SetPadding({ Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom })
    to:SetHorizontalAlignment(from.HorizontalAlignment)
    to:SetVerticalAlignment(from.VerticalAlignment)
end

local function add(menu, container, model)
    local button = new("Button", menu.WidgetTree)
    button:SetStyle(model.WidgetStyle)
    local text, like = new("TextBlock", menu.WidgetTree), textIn(model)
    if like then
        text.Font.FontObject, text.Font.Size = like.Font.FontObject, like.Font.Size
        text.Font.TypefaceFontName = like.Font.TypefaceFontName
    end
    copySlot(model.Slot, container:AddChild(button))
    local slot = button:AddChild(text)
    if like and game.valid(like.Slot) then copySlot(like.Slot, slot) end
    return button
end

-- Like the game's buttons: the one under the mouse is selected, and all but the selected one are dimmed.
local DIMMED = 0.2
local under -- the button under the mouse just now
local function light(button)
    local address = button:GetAddress()
    if button:IsHovered() then
        if under ~= address then button:SetKeyboardFocus() end -- (once: the keys may select another one then)
        under = address
    elseif under == address then
        under = nil
    end
    local a = button:HasKeyboardFocus() and 1 or DIMMED
    if math.abs(button.ColorAndOpacity.A - a) > 0.01 then
        button:SetColorAndOpacity({ R = 1, G = 1, B = 1, A = a })
        button:SetBackgroundColor({ R = 1, G = 1, B = 1, A = a })
    end
end

local function show(button, item)
    local text = textIn(button)
    if text:GetText():ToString() ~= item.text then text:SetText(FText(item.text)) end
    light(button) -- (one that is off stays selectable, or the menu would not hear the keys after its press)
end

-- Puts these items into a menu, next to one of its buttons and looking like it.
function buttons.fill(menu, model, items)
    local container = model:GetParent()
    local list = ours(container)
    while #list < #items do list[#list + 1] = add(menu, container, model) end
    for i, button in ipairs(list) do
        if items[i] then show(button, items[i]) end
        local gone = items[i] == nil
        if gone ~= (button:GetVisibility() == COLLAPSED) then button:SetVisibility(gone and COLLAPSED or 0) end
    end
end

-- The game's pause menu while it is on screen, or nil.
local function pauseMenu()
    local pc = game.controller()
    local menu = pc and pc:IsA("/Script/CrabChampions.CrabPC") and pc.InGameMenuUI
    return game.valid(menu) and menu:IsInViewport() and menu:IsVisible() and menu or nil
end

local pauseItems = {}
-- Call often; wanted() gives the items, and is only asked while the menu is there.
function buttons.pause(wanted)
    local menu = not broken and pauseMenu()
    if not menu then return end
    pauseItems = wanted()
    local ok, err = pcall(buttons.fill, menu, menu.QuitToLobbyButton, pauseItems)
    if not ok then
        broken = true
        log.info("no buttons in the pause menu: %s", tostring(err))
    end
end

local WIDTH, HEIGHT, GAP, BOTTOM, LAYER = 220, 52, 16, 24, 1000
local over -- the buttons on the end screen: { said = what they say, list, items, controller = whose screen it is }

-- A change of map takes them away; what is left of them must not be touched.
local function forget()
    local pc = game.controller()
    if over and not (pc and pc:GetAddress() == over.controller) then over = nil end
    return pc
end

-- Call often: shows these items on the end screen, or takes them away (nil).
function buttons.over(items)
    local pc = forget()
    if not pc then return end
    if not items or #items == 0 then
        if over then ui.hide("over") end
        over = nil
        return
    end
    local said = {}
    for i, item in ipairs(items) do said[i] = item.text end
    said = table.concat(said, "|")
    if not over or over.said ~= said then
        local screen, list = ui.screen("over"), {}
        local w, h = ui.size()
        local x = (w - #items * (WIDTH + GAP) + GAP) / 2
        for i, item in ipairs(items) do
            list[i] = ui.button(screen, x + (i - 1) * (WIDTH + GAP), h - HEIGHT - BOTTOM, WIDTH, HEIGHT, 18, item.text, i)
            ui.enable(list[i], not item.off)
        end
        ui.show(screen, LAYER)
        over = { said = said, list = list, controller = pc:GetAddress() }
    end
    over.items = items
    ui.hit(over.list)
end

-- Call on a click: presses the button under the mouse.
function buttons.click()
    forget()
    if over then
        local b = ui.hit(over.list)
        if b then over.items[b.action].act() end
        return
    end
    local menu = not broken and pauseMenu()
    if not menu then return end
    for i, button in ipairs(ours(menu.QuitToLobbyButton:GetParent())) do
        local item = pauseItems[i]
        if item and not item.off and button:IsHovered() then return item.act(menu) end
    end
end

return buttons
