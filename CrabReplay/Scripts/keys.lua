--[[
    The keys that can be chosen for the controls. Unreal and UE4SS have different names for the same key. The replay's
    controls ask Unreal; the key that saves a run and opens the menu is heard by UE4SS, which does not know them all.
    Esc and the mouse are missing on purpose: they always do the same.
--]]
local keys = {}

local list, byName = {}, {}
local function add(name, label, ue4ss)
    local k = { name = name, label = label or name, ue4ss = ue4ss }
    list[#list + 1] = k
    if ue4ss then byName[ue4ss:upper()] = k end
end

for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):gmatch(".") do add(c, c, c) end
for i, n in ipairs{ "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" } do
    add(n, tostring(i - 1), n:upper())
    add("NumPad" .. n, "Num " .. i - 1, "NUM_" .. n:upper())
end
for i = 1, 12 do add("F" .. i, nil, "F" .. i) end
for _, k in ipairs{
    { "SpaceBar", "Space", "SPACE" }, { "Left", "Left", "LEFT_ARROW" }, { "Right", "Right", "RIGHT_ARROW" }, { "Up", "Up", "UP_ARROW" },
    { "Down", "Down", "DOWN_ARROW" }, { "PageUp", "Page Up", "PAGE_UP" }, { "PageDown", "Page Down", "PAGE_DOWN" },
    { "Home", "Home", "HOME" }, { "End", "End", "END" }, { "Insert", "Insert", "INS" }, { "Delete", "Delete", "DEL" },
    { "BackSpace", "Backspace", "BACKSPACE" }, { "Tab", "Tab", "TAB" }, { "Enter", "Enter", "RETURN" },
    { "Add", "Num +", "ADD" }, { "Subtract", "Num -", "SUBTRACT" }, { "Multiply", "Num *", "MULTIPLY" },
    { "Divide", "Num /", "DIVIDE" }, { "Decimal", "Num .", "DECIMAL" },
    { "Comma", "Comma", "OEM_COMMA" }, { "Period", "Period", "OEM_PERIOD" }, { "Hyphen", "-", "OEM_MINUS" }, { "Equals", "=", "OEM_PLUS" },
    -- (which key these are for UE4SS depends on the keyboard's language)
    { "Semicolon", ";" }, { "Apostrophe", "'" }, { "Slash", "/" }, { "Backslash", "\\" }, { "LeftBracket", "[" }, { "RightBracket", "]" }, { "Tilde", "`" },
    -- (UE4SS only knows these together with another key)
    { "LeftShift", "Left Shift" }, { "RightShift", "Right Shift" }, { "LeftControl", "Left Ctrl" }, { "RightControl", "Right Ctrl" },
    { "LeftAlt", "Left Alt" }, { "RightAlt", "Right Alt" },
} do add(k[1], k[2], k[3]) end
for _, k in ipairs(list) do byName[k.name:upper()] = k end

-- A key by either of its names, in capitals or not: its Unreal name, or nil.
function keys.find(text)
    local k = byName[tostring(text):upper()]
    return k and k.name
end

function keys.label(name) return byName[name:upper()].label end
function keys.ue4ss(name) return byName[name:upper()].ue4ss end

-- All of them: { { name, label, ue4ss }, ... }
function keys.all() return list end

return keys
