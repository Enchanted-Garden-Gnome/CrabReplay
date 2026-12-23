--[[
    Turns the game's state, read a few times a second, into the events the recording needs. Pure logic.

    state = { islandType, matchState, island, difficulty, map, players, replay }: the game's own names for the
    first two; map = the short name of the visible island level, or nil; replay = a replay is being shown.

    Events, by kind:
        newRun    { difficulty }           a run started
        otherRun                           a run with friends started; it gives no more events
        continued { difficulty, island }   an earlier run goes on, on this island
        arrived   { island, type, map }    the island before is gone: start recording; the new one's map is
                                           often still loading (map = nil)
        map       { map }                  the map that was still loading is there
        left                               the island is over: stop recording
        ended     { result }               the end screen: "win" or "loss"
        lobby     { fromRun, won }         in the lobby; fromRun = a run was just left
--]]
local watcher = {}

local NOT_AN_ISLAND = { None = true, Lobby = true, NewRun = true, ContinueRun = true }
local MINIGAME = { Arcade = true, Holdout = true }
local WIN_ISLAND = 29 -- a run is won on Crab Island, or by going on to island 29

local Watcher = {}
Watcher.__index = Watcher

function watcher.new()
    -- place: nil (not known yet, or a replay), "lobby", "run", or "ignored" (a minigame, or a run with friends)
    return setmetatable({ place = nil, run = nil }, Watcher)
end

-- "lobby", "run", "ignored", or nil (see watcher.new).
function Watcher:where() return self.place end

-- Will the next island be recorded?
function Watcher:expecting()
    return self.place == "lobby" or self.place == "run" and not self.run.shared and not self.run.ended
end

-- The crab entered a portal.
function Watcher:leaving()
    local run = self.run
    if not (run and run.recording) then return {} end
    run.recording = false
    return { { kind = "left" } }
end

local function endRun(self, events)
    for _, e in ipairs(self:leaving()) do events[#events + 1] = e end
    self.run.ended = true
    events[#events + 1] = { kind = "ended", result = self.run.won and "win" or "loss" }
end

function Watcher:update(state)
    local events = {}
    if not state then return events end
    if state.replay then
        if self.place == "lobby" then self.place = nil end
        return events
    end

    if state.islandType == "Lobby" then
        if self.place == "lobby" then return events end
        local run = self.run
        if run then
            if run.dying and not run.ended then endRun(self, events) end
            for _, e in ipairs(self:leaving()) do events[#events + 1] = e end
        end
        events[#events + 1] = { kind = "lobby", fromRun = run ~= nil, won = run ~= nil and run.won }
        self.place, self.run = "lobby", nil
        return events
    end
    -- (a level that is still loading can briefly report no type, island or difficulty)
    if NOT_AN_ISLAND[state.islandType] or state.island < 1 or state.difficulty == "None" then return events end

    if self.place ~= "run" and self.place ~= "ignored" then
        if MINIGAME[state.islandType] or state.players > 1 then
            self.place = "ignored"
            if state.players > 1 then events[1] = { kind = "otherRun" } end
        else
            self.place = "run"
            self.run = { won = false, recording = false }
            -- the game never offers to continue a run on island 1
            events[1] = state.island == 1 and { kind = "newRun", difficulty = state.difficulty }
                or { kind = "continued", difficulty = state.difficulty, island = state.island }
        end
    end
    local run = self.run
    if not run or run.ended then return events end

    if state.islandType == "CrabIsland" or state.island >= WIN_ISLAND then run.won = true end
    if state.players > 1 then run.shared = true end
    if run.shared or (run.island and run.island ~= state.island) then
        for _, e in ipairs(self:leaving()) do events[#events + 1] = e end
    end

    if not state.map then run.map = nil end -- the old island is gone; the next may use the same map
    if state.matchState == "AllPlayersEliminated" then
        run.dying = true
    elseif state.matchState == "GameOver" then
        endRun(self, events)
    elseif state.map == "Lobby" then
        return events
    elseif not run.shared and run.island ~= state.island and (not state.map or state.map ~= run.map) then
        run.island, run.map, run.recording = state.island, state.map, true
        events[#events + 1] = { kind = "arrived", island = state.island, type = state.islandType, map = state.map }
    elseif run.recording and not run.map and state.map then
        run.map = state.map
        events[#events + 1] = { kind = "map", map = state.map }
    end
    return events
end

return watcher
