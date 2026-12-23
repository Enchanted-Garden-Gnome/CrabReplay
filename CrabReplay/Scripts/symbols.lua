--[[
    The game's symbols for islands and for what a portal leads to: the ones that float in the portals, in their
    colours. The game only has those as 3D models, so the mod has pictures of them (see tools/make_symbols.py).
    Islands whose portal has none of its own (Arena, Horde, Demolition) get the one from the portal's popup.

    A symbol is { name, tint } and either file = a picture in the mod's Symbols folder or path = one of the game's.
--]]
local symbols = {}

local POPUP = "/Game/UI/Icon/Old/"

local function tint(r, g, b) return { R = r, G = g, B = b, A = 1 } end
local RED, ORANGE, GOLD, YELLOW = tint(1, 0.06, 0.04), tint(1, 0.35, 0.05), tint(1, 0.6, 0), tint(1, 0.45, 0.02)
local GREEN, LIME, CYAN, BLUE = tint(0.35, 1, 0.02), tint(0.6, 1, 0.02), tint(0.08, 0.75, 1), tint(0.25, 0.4, 1)
local PURPLE, MAGENTA, PINK = tint(0.5, 0.15, 1), tint(0.8, 0.1, 1), tint(1, 0.1, 0.35)

local ISLANDS = {
    Arena = { path = POPUP .. "Island/T_Icon_Horde", tint = ORANGE }, Horde = { path = POPUP .. "Island/T_Icon_Horde", tint = BLUE },
    Demolition = { path = POPUP .. "T_Icon_Fire", tint = RED },
    Shop = { file = "Shop", tint = BLUE }, Elite = { file = "Elite", tint = PURPLE }, Boss = { file = "Boss", tint = RED },
    Parkour = { file = "Parkour", tint = ORANGE }, Gauntlet = { file = "CrabIsland", tint = RED }, CrabIsland = { file = "CrabIsland", tint = GOLD },
    Biome = { file = "NewRun", tint = GREEN }, Loop = { file = "Loop", tint = PINK },
}
local CHESTS = {
    Damage = { "Damage", RED }, Critical = { "Critical", RED }, Elemental = { "Elemental", YELLOW }, Speed = { "Speed", CYAN }, Luck = { "Luck", PURPLE },
    Health = { "Health", LIME }, Economy = { "Economy", GOLD }, Skill = { "Skill", GOLD }, Greed = { "Greed", RED }, Upgrade = { "Upgrade", MAGENTA },
    Random = { "Random", MAGENTA }, Relic = { "Relic", ORANGE }, Spiked = { "Spiked", RED }, Regeneration = { "Spiked", GREEN }, Anvil = { "Anvil", RED },
    -- (one anvil for all of these: their name is shown, too)
    Epic = { "Anvil", PURPLE, true }, Legendary = { "Anvil", ORANGE, true }, Key = { "Anvil", ORANGE, true }, Lesser = { "Anvil", ORANGE, true },
}

-- The symbol of an island type ("Shop", "CrabIsland" or "Crab Island"), or nil.
function symbols.island(type)
    local s = type and ISLANDS[(type:gsub(" ", ""))]
    return s and { name = type, file = s.file, path = s.path, tint = s.tint } or nil
end

-- What a portal leads to, from its text ("Arena, Damage, Flawless, 2 challenges"): { icons = symbols, text = the rest }
function symbols.portal(text)
    local icons, words = {}, {}
    for part in (text .. ", "):gmatch("(.-), ") do
        local island, chest, challenges = symbols.island(part), CHESTS[(part:gsub(" Chest$", ""))], part:match("^(%d+) challenges?$")
        if island then icons[#icons + 1] = island
        elseif chest then
            icons[#icons + 1] = { name = part, file = chest[1], tint = chest[2], named = chest[3] }
            if chest[3] then words[#words + 1] = part end
        elseif challenges then
            for _ = 1, tonumber(challenges) do icons[#icons + 1] = { name = "challenge", path = POPUP .. "Island/T_Icon_Challenge", tint = RED } end
        else words[#words + 1] = part end
    end
    return { icons = icons, text = table.concat(words, ", ") }
end

-- The names of all pictures in use.
function symbols.files()
    local list = {}
    for _, s in pairs(ISLANDS) do list[#list + 1] = s.file end
    for _, s in pairs(CHESTS) do list[#list + 1] = s[1] end
    return list
end

return symbols
