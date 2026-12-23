-- The watcher: the game's state, poll by poll, turned into "a run started", "arrived on an island" and so on.
local W = require("watcher")

local function st(t)
    return { islandType = t[1], matchState = t[2], island = t[3], map = t[4], difficulty = t.difficulty or "Gold",
        players = t.players or 1, replay = t.replay }
end
local function kinds(events) local t = {} for i, e in ipairs(events) do t[i] = e.kind end return table.concat(t, ",") end
local function eq(got, want) if got ~= want then error("got '" .. tostring(got) .. "', want '" .. tostring(want) .. "'", 2) end end

local LOBBY = st{ "Lobby", "WaitingToStart", 0, "Lobby" }
local ISLAND1 = st{ "Arena", "StartedIsland", 1, "Tropical_Arena_A" }
local SHOP2 = st{ "Shop", "StartedIsland", 2, "Tropical_Shop_A" }
-- A watcher that has seen these states.
local function after(...) local w = W.new() for _, s in ipairs{ ... } do w:update(s) end return w end

local tests = {}

function tests.a_run_from_lobby_to_loss()
    local w = W.new()
    eq(kinds(w:update(LOBBY)), "lobby")
    eq(kinds(w:update(st{ "NewRun", "PortalCountdown", 0, "Lobby" })), "")
    local e = w:update(st{ "Arena", "StartedIsland", 1, nil }) -- the map is not visible yet: recording starts before it
    eq(kinds(e), "newRun,arrived") eq(e[1].difficulty, "Gold") eq(e[2].island, 1) eq(e[2].type, "Arena") eq(e[2].map, nil)
    e = w:update(ISLAND1)
    eq(kinds(e), "map") eq(e[1].map, "Tropical_Arena_A")
    eq(kinds(w:update(ISLAND1)), "")
    eq(kinds(w:update(st{ "Arena", "ClearedIsland", 1, "Tropical_Arena_A" })), "") -- looting is recorded too
    eq(kinds(w:leaving()), "left") eq(kinds(w:leaving()), "")
    eq(kinds(w:update(st{ "Arena", "ClearedIsland", 1, "Tropical_Arena_A" })), "") -- still the old island
    eq(kinds(w:update(st{ "Shop", "WaitingToStart", 2, nil })), "arrived")
    eq(kinds(w:update(SHOP2)), "map")
    eq(kinds(w:update(st{ "Shop", "AllPlayersEliminated", 2, "Tropical_Shop_A" })), "") -- keep the death
    e = w:update(st{ "Shop", "GameOver", 2, "Tropical_Shop_A" })
    eq(kinds(e), "left,ended") eq(e[2].result, "loss")
    eq(kinds(w:update(st{ "Shop", "GameOver", 2, "Tropical_Shop_A" })), "")
    e = w:update(LOBBY)
    eq(kinds(e), "lobby") eq(e[1].fromRun, true)
end

function tests.first_island_above_1_is_continued()
    local e = after(LOBBY):update(st{ "Horde", "StartedIsland", 4, "Tropical_Horde_A" })
    eq(kinds(e), "continued,arrived") eq(e[1].island, 4) eq(e[1].difficulty, "Gold")
end

function tests.missed_portal_hook_still_gives_left_then_arrived()
    eq(kinds(after(LOBBY, ISLAND1):update(SHOP2)), "left,arrived")
end

function tests.missed_portal_hook_with_the_old_map_still_up_waits_for_the_new_one()
    local w = after(LOBBY, ISLAND1)
    eq(kinds(w:update(st{ "Shop", "WaitingToStart", 2, "Tropical_Arena_A" })), "left")
    eq(kinds(w:update(SHOP2)), "arrived")
end

function tests.the_same_map_twice_in_a_row_is_two_islands()
    local w = after(LOBBY, ISLAND1)
    w:leaving()
    eq(kinds(w:update(st{ "Arena", "WaitingToStart", 2, nil })), "arrived")
    eq(kinds(w:update(st{ "Arena", "StartedIsland", 2, "Tropical_Arena_A" })), "map")
end

function tests.a_map_already_there_on_arrival_comes_with_it()
    local w = after(LOBBY)
    local e = w:update(ISLAND1)
    eq(kinds(e), "newRun,arrived") eq(e[2].map, "Tropical_Arena_A") eq(kinds(w:update(ISLAND1)), "")
end

function tests.no_map_event_after_leaving()
    local w = after(LOBBY, st{ "Arena", "StartedIsland", 1, nil })
    w:leaving()
    eq(kinds(w:update(ISLAND1)), "")
end

function tests.the_lobby_map_is_never_an_island()
    eq(kinds(after(LOBBY):update(st{ "Arena", "WaitingToStart", 1, "Lobby" })), "newRun")
end

function tests.reaching_CrabIsland_or_island_29_makes_result_win()
    for _, s in ipairs{ { "CrabIsland", 28 }, { "Arena", 29 } } do
        local w = after(LOBBY, ISLAND1, st{ s[1], "StartedIsland", s[2], "Some_Map" })
        eq(w:update(st{ s[1], "GameOver", s[2], "Some_Map" })[2].result, "win")
    end
    local w = after(LOBBY, ISLAND1, st{ "Arena", "StartedIsland", 28, "Some_Map" })
    eq(w:update(st{ "Arena", "GameOver", 28, "Some_Map" })[2].result, "loss")
end

function tests.leaving_after_a_win_tells_the_lobby()
    local e = after(LOBBY, ISLAND1, st{ "CrabIsland", "StartedIsland", 28, "Some_Map" }):update(LOBBY)
    eq(kinds(e), "left,lobby") eq(e[2].won, true)
end

function tests.quit_mid_island_gives_left_then_lobby()
    local e = after(LOBBY, ISLAND1):update(LOBBY)
    eq(kinds(e), "left,lobby") eq(e[2].fromRun, true) eq(e[2].won, false)
end

function tests.lobby_straight_after_death_still_ends_the_run()
    local e = after(LOBBY, ISLAND1, st{ "Arena", "AllPlayersEliminated", 1, "Tropical_Arena_A" }):update(LOBBY)
    eq(kinds(e), "left,ended,lobby") eq(e[2].result, "loss")
end

function tests.arcade_and_holdout_give_no_events()
    for _, kind in ipairs{ "Arcade", "Holdout" } do
        local w = after(LOBBY)
        eq(kinds(w:update(st{ kind, "StartedIsland", 1, "Some_Map" })), "")
        eq(kinds(w:update(st{ kind, "GameOver", 1, "Some_Map" })), "")
        local e = w:update(LOBBY)
        eq(kinds(e), "lobby") eq(e[1].fromRun, false)
    end
end

function tests.second_player_gives_left_and_no_more_arrived_until_lobby()
    local w = after(LOBBY, ISLAND1)
    eq(kinds(w:update(st{ "Arena", "StartedIsland", 1, "Tropical_Arena_A", players = 2 })), "left")
    eq(kinds(w:update(ISLAND1)), "") eq(kinds(w:update(SHOP2)), "") -- also after they left again
    local e = w:update(LOBBY)
    eq(kinds(e), "lobby") eq(e[1].fromRun, true)
    eq(kinds(w:update(ISLAND1)), "newRun,arrived")
end

function tests.a_run_with_friends_gives_no_events()
    local w = after(LOBBY)
    eq(kinds(w:update(st{ "Arena", "StartedIsland", 1, "Tropical_Arena_A", players = 2 })), "otherRun")
    eq(kinds(w:update(SHOP2)), "")
    eq(w:update(LOBBY)[1].fromRun, false)
end

function tests.replay_state_gives_no_events_and_lobby_after_it_has_fromRun_false()
    local w = after(LOBBY)
    eq(kinds(w:update(st{ "Arena", "StartedIsland", 1, "Tropical_Arena_A", replay = true })), "")
    eq(kinds(w:update(st{ "Arena", "GameOver", 1, "Tropical_Arena_A", replay = true })), "")
    local e = w:update(LOBBY)
    eq(kinds(e), "lobby") eq(e[1].fromRun, false)
end

function tests.lobby_event_only_once_per_visit()
    eq(kinds(after(LOBBY):update(LOBBY)), "")
end

function tests.no_state_or_a_half_loaded_one_gives_no_events()
    local w = after(LOBBY, ISLAND1)
    eq(kinds(w:update(nil)), "")
    eq(kinds(w:update(st{ "None", "None", 0, nil })), "") -- while the lobby loads
    eq(w:update(LOBBY)[2].fromRun, true)
    eq(kinds(after(LOBBY):update(st{ "Arena", "StartedIsland", 1, "Tropical_Arena_A", difficulty = "None" })), "")
end

local names, failed = {}, {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    local ok, err = pcall(tests[name])
    if not ok then failed[#failed + 1] = name .. ": " .. tostring(err) end
end
if #failed > 0 then error("\n  " .. table.concat(failed, "\n  "), 0) end
