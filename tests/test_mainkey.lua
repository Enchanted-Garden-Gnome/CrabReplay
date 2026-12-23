-- What the main key does, and when the menu may be open during a run.
local mainkey = require("mainkey")
local function eq(got, want) if got ~= want then error(string.format("got %s, want %s", tostring(got), tostring(want)), 2) end end
local function at(islandType, matchState) return { islandType = islandType, matchState = matchState, island = 3 } end

-- an island is quiet once it is cleared; a shop and the victory island have no fight
eq(mainkey.quiet(at("Arena", "StartedIsland")), false)
eq(mainkey.quiet(at("Arena", "ClearedIsland")), true)
eq(mainkey.quiet(at("Shop", "StartedIsland")), true) eq(mainkey.quiet(at("CrabIsland", "StartedIsland")), true)
for _, s in ipairs{ "None", "WaitingToStart", "PortalCountdown", "AllPlayersEliminated", "GameOver", "Restarting" } do
    eq(mainkey.quiet(at("Arena", s)), false) eq(mainkey.quiet(at("Shop", s)), false)
end
eq(mainkey.quiet(nil), false) eq(mainkey.quiet{ replay = true }, false)

local fight, quiet = at("Arena", "StartedIsland"), at("Arena", "ClearedIsland")
local function run(saved, state, clips) return { saved = saved, state = state or "playing", clips = clips or { {} } } end
local function does(place, r, state, on) return mainkey.action(place, r, state, on ~= false) end

eq(does("lobby", nil, at("Lobby", "None")), "menu") eq(does("lobby", nil, at("Lobby", "None"), false), "menu")
-- the first press saves, at any time; the next ones open the menu, but not in a fight
eq(does("run", run(false), fight), "save") eq(does("run", run(false), quiet), "save")
eq(does("run", run(true), quiet), "menu") eq(does("run", run(true), fight), "busy")
-- nothing to save
eq(does("run", run(false, "playing", {}), quiet), "menu") eq(does("run", run(false, "playing", {}), fight), "busy")
eq(does("run", nil, quiet, false), "menu") eq(does("run", nil, fight, false), "off")
-- the end screen has buttons; minigames, runs with friends and replays have nothing
eq(does("run", run(false, "finished"), at("Arena", "GameOver")), nil)
eq(does("ignored", nil, quiet), nil) eq(does(nil, nil, { replay = true }), nil)

-- the menu goes when its place does
eq(mainkey.menuFits("lobby", at("Lobby", "None")), true) eq(mainkey.menuFits("lobby", fight), false) eq(mainkey.menuFits("lobby", nil), false)
eq(mainkey.menuFits(3, quiet), true) eq(mainkey.menuFits(3, fight), false) eq(mainkey.menuFits(2, quiet), false) eq(mainkey.menuFits(3, nil), false)
eq(mainkey.menuFits(3, at("Lobby", "None")), false)
