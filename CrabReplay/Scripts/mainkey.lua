--[[
    What the main key (F9) does. In the lobby it opens the replay menu. In a run the first press saves the run, and
    the next ones open the menu for the run, which is only possible while nothing is being fought. Pure logic; the
    states are those of game.state().
--]]
local mainkey = {}

local NO_FIGHT = { Shop = true, CrabIsland = true } -- (the game never calls these "cleared")

-- Is the crab on an island without a fight?
function mainkey.quiet(state)
    if not state then return false end
    return state.matchState == "ClearedIsland" or state.matchState == "StartedIsland" and NO_FIGHT[state.islandType] == true
end

-- place: see Watcher:where(); run: the library's current run, or nil; recording: is recording switched on?
-- Returns "menu", "save", "busy" (no menu in a fight), "off" (the same, and nothing is recorded), or nil.
function mainkey.action(place, run, state, recording)
    if place == "lobby" then return "menu" end
    if place ~= "run" or run and run.state == "finished" then return nil end
    if run and not run.saved and #run.clips > 0 then return "save" end
    if mainkey.quiet(state) then return "menu" end
    return recording and "busy" or "off"
end

-- May a menu stay open that was opened there ("lobby", or an island's number)?
function mainkey.menuFits(there, state)
    if not state then return false end
    if there == "lobby" then return state.islandType == "Lobby" end
    return there == state.island and state.islandType ~= "Lobby" and mainkey.quiet(state)
end

return mainkey
