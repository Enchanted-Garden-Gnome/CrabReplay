-- Which symbols stand for an island and for what a portal leads to.
local symbols = require("symbols")
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end
local function names(p) local t = {} for i, s in ipairs(p.icons) do t[i] = s.name .. ":" .. (s.file or s.path:match("T_Icon_(.*)")) end return table.concat(t, " ") end

eq(symbols.island("Shop").file, "Shop") eq(symbols.island("CrabIsland").file, "CrabIsland")
eq(symbols.island("Crab Island").file, "CrabIsland") -- (portals are kept in words)
eq(symbols.island("Something New"), nil) eq(symbols.island(nil), nil)
-- these have no symbol of their own in the portal: the popup's, the same swords for both, in the portal's colour
eq(symbols.island("Arena").path, "/Game/UI/Icon/Old/Island/T_Icon_Horde") eq(symbols.island("Horde").path, symbols.island("Arena").path)
assert(symbols.island("Arena").tint.R > symbols.island("Arena").tint.B and symbols.island("Horde").tint.B > symbols.island("Horde").tint.R)

-- a reward is the symbol that floats in the portal, in its colour
local p = symbols.portal("Arena, Speed, Flawless, 2 challenges")
eq(names(p), "Arena:Horde Speed:Speed challenge:Challenge challenge:Challenge") eq(p.text, "Flawless")
assert(p.icons[2].tint.B > p.icons[2].tint.R, "Speed is blue")
p = symbols.portal("Shop") eq(names(p), "Shop:Shop") eq(p.text, "")
p = symbols.portal("Elite, Relic Chest, 1 challenge") eq(names(p), "Elite:Elite Relic Chest:Relic challenge:Challenge")
p = symbols.portal("Demolition, Spiked Chest, Gilded") eq(names(p), "Demolition:Fire Spiked Chest:Spiked") eq(p.text, "Gilded")
p = symbols.portal("Arena, Upgrade") eq(names(p), "Arena:Horde Upgrade:Upgrade") eq(p.text, "")
-- the game shows one anvil for all of these, so the name stays
p = symbols.portal("Arena, Epic Chest") eq(names(p), "Arena:Horde Epic Chest:Anvil") eq(p.text, "Epic Chest")
-- nothing known about it: just the words
p = symbols.portal("Start of the run") eq(#p.icons, 0) eq(p.text, "Start of the run")
p = symbols.portal("New Kind, Health") eq(names(p), "Health:Health") eq(p.text, "New Kind")

-- every picture is there
local here = package.path:match("([^;]+)/Scripts/%?%.lua$")
for _, name in ipairs(symbols.files()) do assert(io.open(here .. "/Symbols/" .. name .. ".png", "rb"), "no picture " .. name):close() end
