--[[
    Crab Replay - records every run, island by island, and plays saved runs back.
    The watcher says what happens in the game, the library decides which recordings are kept, and the recorder
    makes them; this file connects them.
--]]
local log = require("log")
local settings = require("settings")
local keys = require("keys")
local files = require("files")
local game = require("game")
local recorder = require("recorder")
local player = require("player")
local camera = require("camera")
local bar = require("bar")
local menu = require("menu")
local mainkey = require("mainkey")
local collect = require("collect")
local timeline = require("timeline")
local buttons = require("buttons")

local POLL_MS = 250
local TRAVEL_S = 20      -- longest time to look every frame for the next island
local LEAVE_MS = 150     -- after entering a portal: late enough for the last shots, before the island is gone
local SETTLE_MS = 5000   -- the lobby's portals (is there a Continue Run?) take a moment to appear
local AUTOSAVE_ISLAND = 4 -- the first island on which the game saves a run

local scripts = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/"):match("^(.*)/")
local SETTINGS = scripts .. "/settings.txt"
if not settings.load(function() return files.read(SETTINGS) end, function(text) return files.write(SETTINGS, text) end) then
    log.info("settings.txt could not be made")
end
local function recordingOn() return settings.get("record") == 1 end

local library = require("library")
local lib = library.new(files.io(), function(text) log.info("%s", text) end)
local watch = require("watcher").new()

local failed = false      -- recording broke; no more of it in this run
local stopped = false     -- the player stopped recording; no more of it in this run
local canResume = false   -- the game has saved this run, so it can be continued
local island              -- the island the crab is on, nil in between
local mapKnown = false    -- its map is on screen
local travelling = false  -- from entering a portal until the next island is there
local leftAt = 0          -- when it began
local settling            -- the lobby event still waiting for the portals
local waiting             -- a replay was chosen and starts once that is settled

local function fail(why)
    failed = true
    log.info("recording stopped for this run: %s", why)
    game.notify("Replay recording failed for this run")
end

-- The stats must never get in the way of recording.
local function note(what, ...) log.guarded("stats", collect[what])(...) end

local function settle(canContinue)
    if not settling then return end
    lib:lobby{ fromRun = settling.fromRun, won = settling.won, canContinue = canContinue }
    settling = nil
end

local function save()
    local run = lib:current()
    local result = lib:save(recorder.elapsed())
    if not result then return end
    log.info("save: %s", result)
    note("write")
    if result == "failed" then return game.notify("The replay could not be saved") end
    if run.state == "finished" then return end -- (the button says it)
    if result == "saved" and not menu.isOpen() then game.notify("Replay will be saved") end
end

local function covered(on) -- the cover and the controls, and no crab that could walk into a portal meanwhile
    if on then bar.start() else bar.stop() end
    game.crabInput(not on)
end

local function callOff()
    waiting = nil
    covered(false)
end

-- at: the second of that island to begin at
local function play(run, index, at)
    if player.isOpen() or watch:where() ~= "lobby" then return end
    local mine = {}
    waiting = mine
    covered(true)
    local function try()
        if waiting ~= mine then return end -- (called off)
        if watch:where() ~= "lobby" then return callOff() end
        -- (what happens to the last run is decided first; that needs the lobby)
        if settling then return ExecuteInGameThreadWithDelay(250, log.guarded("play", try)) end
        waiting = nil
        log.info("watching the run of %s from island %d", run.date, run.clips[index].island)
        player.open(run.clips, index, {
            onClip = camera.start,
            onEnd = function(message)
                camera.stop()
                covered(false)
                if message then game.notify(message) end
            end,
        }, at)
    end
    try()
end

-- The stats of the run being played, over the pause menu or (nil) the end screen. The game's screen is hidden
-- meanwhile, as it would be clicked.
local BACK_MS = 200 -- the key that closed the stats must not reach the menu, too
local goingBack = false -- until then the game's screen is still hidden, and there are no buttons
local function runTitle(stats)
    local run = lib:current()
    return run and string.format("%s, %d island%s", run.difficulty, #stats.islands, #stats.islands == 1 and "" or "s")
end

local function showRunStats(over)
    local stats = collect.current()
    if not stats or timeline.isOpen() or goingBack then return end
    local field = over and "InGameMenuUI" or "GameOverUI"
    over = game.controller()[field]
    local before, address
    if game.valid(over) then before, address = over:GetVisibility(), over:GetAddress() end
    local function back()
        goingBack = false
        local pc = game.controller()
        local menu = pc and address and pc[field]
        if not game.valid(menu) or menu:GetAddress() ~= address then return end
        menu:SetVisibility(before)
        game.refocus(menu)
    end
    buttons.over(nil)
    local opened = timeline.open{
        run = stats, latest = true, title = runTitle(stats), saved = library.savedMoment(lib:current()),
        onClose = function()
            goingBack = true
            ExecuteInGameThreadWithDelay(BACK_MS, log.guarded("back to the menu", back))
        end,
    }
    if opened and address then over:SetVisibility(2) end -- (hidden)
end

local function clipOf(run, island)
    for i, c in ipairs(run.clips) do if c.island == island then return i end end
end

local function showSavedStats(run)
    local stats = collect.load(run.id)
    if not stats or #stats.islands == 0 then return game.notify("The stats of this run cannot be read") end
    menu.suspend()
    timeline.open{
        run = stats, title = string.format("%s, %s", run.date, run.difficulty), saved = library.savedMoment(run), onClose = menu.resume,
        canPlay = function(island) return clipOf(run, island) ~= nil end,
        play = function(island, at)
            menu.close()
            play(run, clipOf(run, island), at)
        end,
    }
end

-- A setting was changed in the menu.
local function changed()
    if not files.write(SETTINGS, settings.text()) then game.notify("The settings could not be saved") end
    recorder.useRate()
    if recordingOn() and watch:where() == "lobby" then recorder.prepare() end
end

-- No more recording in this run; what there is of it stays.
local function stopRecording()
    if stopped or not recordingOn() then return end
    stopped = true
    log.info("the player stopped recording")
    note("left")
    if recorder.recording() then lib:endClip(recorder.stop()) end
end

local menuAt -- where the menu was opened: "lobby" or an island's number

local function openRunMenu(state)
    menuAt = state.island
    menu.open{
        now = function()
            local run = lib:current()
            local how = not (run and recordingOn()) and "off" or stopped and "stopped" or failed and "failed" or "on"
            return run, how, collect.current() ~= nil
        end,
        save = save,
        stop = stopRecording,
        stats = function()
            local stats = collect.current()
            if not stats then return end
            menu.suspend()
            timeline.open{ run = stats, latest = true, title = runTitle(stats), saved = library.savedMoment(lib:current()), onClose = menu.resume }
        end,
        changed = changed,
    }
end

local function openMenu()
    local state = game.state()
    if not state or state.islandType ~= "Lobby" then return end -- (a run is about to start)
    if state.players > 1 then return game.notify("Replays can only be watched alone") end
    menuAt = "lobby"
    menu.open{
        build = game.build(),
        runs = function() return lib:saved() end,
        delete = function(id) lib:delete(id) end,
        play = play,
        hasStats = function(run) return collect.has(run.id) end,
        stats = showSavedStats,
        changed = changed,
    }
end

-- See mainkey.lua. (On the end screen there is a button to save.)
local function onKey()
    if waiting or player.isOpen() or game.inReplay() or menu.choosingKey() then return end
    local state = game.state()
    local what = mainkey.action(watch:where(), lib:current(), state, recordingOn())
    if what == "save" and not menu.isOpen() then return save() end
    if timeline.isOpen() then return end
    if menu.isOpen() then return menu.close() end
    if what == "off" then return game.notify("Recording is off") end
    if what == "busy" then return game.notify("Clear the island to open the menu") end
    if what ~= "menu" then return end
    if watch:where() == "lobby" then openMenu() else openRunMenu(state) end
end

-- The buttons for a run: only the ones that do something.
local function runButtons()
    local items, run = {}, lib:current()
    if run and #run.clips > 0 then
        items[1] = { text = run.saved and "REPLAY SAVED" or "SAVE REPLAY", off = run.saved, act = function() save() end }
    end
    if run and collect.running() then items[#items + 1] = { text = "RUN STATS", act = showRunStats } end
    return items
end

local function pauseButtons()
    if game.inReplay() or waiting then return {} end
    if watch:where() ~= "lobby" then return runButtons() end
    return { { text = "REPLAYS", act = function(pause)
        pause:OnPressedResumeButton()
        local tries = 0
        local function try()
            tries = tries + 1
            if game.menuOpen() and tries < 20 then return ExecuteInGameThreadWithDelay(50, log.guarded("replays", try)) end
            openMenu()
        end
        ExecuteInGameThreadWithDelay(50, log.guarded("replays", try))
    end } }
end

local function updateButtons()
    if timeline.isOpen() or goingBack then return end
    buttons.pause(pauseButtons)
    local run = lib:current()
    -- (a finished run is only still there until the lobby)
    buttons.over(run and run.state == "finished" and watch:where() ~= "lobby" and not game.inReplay() and runButtons() or nil)
end

local function onClick()
    if timeline.isOpen() then return timeline.click() end
    if menu.isOpen() then return menu.click() end
    buttons.click()
end

local handlers = {}

-- With recording off nothing is collected, and replays that are already there stay as they are.
function handlers.newRun(e)
    if not recordingOn() then return handlers.otherRun() end
    settle(false)
    failed, stopped, canResume = false, false, false
    note("newRun", lib:newRun{ difficulty = e.difficulty, build = game.build() }.id)
end

function handlers.otherRun()
    settle(false)
    lib:otherRun()
    note("stop")
end

function handlers.continued(e)
    if not recordingOn() then
        settle(true)
        return note("stop")
    end
    settling = nil -- (the library finds the run by itself)
    failed, stopped, canResume = false, false, true
    note("continued", lib:continueRun{ difficulty = e.difficulty, build = game.build(), island = e.island }.id, e.island)
end

local function record(e)
    if failed or stopped or not recordingOn() then return end
    local file = lib:beginClip(e)
    if not file then return fail("the list of recordings could not be written") end
    if not recorder.start(file) then
        lib:dropClip()
        return fail("the engine did not start recording")
    end
    log.info("recording island %d (%s)", e.island, e.type)
end

function handlers.arrived(e)
    island, travelling, mapKnown = e.island, false, e.map ~= nil
    if e.island >= AUTOSAVE_ISLAND then canResume = true end
    record(e)
    if not stopped then note("arrived", e) end -- (after the recording has begun: their times are the same)
end

function handlers.map(e)
    mapKnown = true
    lib:setMap(e.map)
    if not stopped then note("map", e.map) end
end

function handlers.left()
    island = nil
    note("left")
    if not recorder.recording() then return end
    local length = recorder.stop()
    lib:endClip(length)
    log.info("recorded %.1f s", length)
end

function handlers.ended(e)
    lib:finish(e.result)
    note("left") -- (writes the last island, however the run ended)
end

function handlers.lobby(e)
    travelling = false
    note("stop")
    if recordingOn() then recorder.prepare() end
    settling = e
    ExecuteInGameThreadWithDelay(SETTLE_MS, log.guarded("lobby", function()
        if settling ~= e then return end
        local ok, can = pcall(game.canContinue)
        settle(canResume and (can or not ok)) -- (not known: rather keep a run too long)
    end))
end

local function handle(events)
    for _, e in ipairs(events) do
        log.info("%s%s", e.kind, e.island and " " .. e.island or "")
        handlers[e.kind](e)
    end
end

local function poll()
    if not recorder.check() and island and game.state() then
        -- (when the world itself is gone, the watcher reports that the island was left)
        local state = game.state()
        if state.island == island then
            lib:endClip(recorder.stop())
            fail("the engine stopped recording")
        end
    end
    local state = game.state(not (island and mapKnown))
    handle(watch:update(state))
    if island then note("poll") end
    if menu.isOpen() and not mainkey.menuFits(menuAt, state) then
        timeline.close() -- (the stats opened from the menu belong to it)
        menu.close()
    end
end

local function onEscape()
    if timeline.isOpen() then return timeline.close() end
    if menu.keepKey() then return end
    if menu.isOpen() then return menu.close() end
    if waiting then return callOff() end
    if player.isOpen() then return player.close() end
    if game.inReplay() and recorder.active() then game.console("disconnect") end -- (a replay left on its own)
end

local started = false
local function start()
    if started then return end
    started = true
    lib:startup()
    note("listen")
    LoopInGameThreadWithDelay(POLL_MS, log.guarded("poll", poll))
    LoopInGameThreadWithDelay(50, log.guarded("menu", function()
        menu.hover()
        timeline.hover()
        updateButtons()
    end))
    LoopInGameThreadWithDelay(1, log.guarded("choosing a key", menu.listen))
    -- The recording has to run for a few frames before the crab appears, or its first shots are lost. So it starts
    -- as soon as the old island is gone, while the new one is still loading: look every frame.
    LoopInGameThreadWithDelay(1, log.guarded("travel", function()
        if travelling and not island and watch:expecting() and os.clock() - leftAt < TRAVEL_S then poll() end
    end))
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPrePortal", log.guarded("portal", function()
        travelling, leftAt = true, os.clock()
        ExecuteInGameThreadWithDelay(LEAVE_MS, log.guarded("leaving", function() handle(watch:leaving()) end))
    end))
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPostPortal", log.guarded("arrival", poll))
end

-- Start once a player exists, to keep the game's start-up light.
RegisterHook("/Script/Engine.PlayerController:ClientRestart", log.guarded("start", start))

local function bind(key, what, fn)
    RegisterKeyBind(key, function() ExecuteInGameThread(log.guarded(what, fn)) end)
end
-- (every key is listened for, as the settings page can choose another one at any time)
for _, k in ipairs(keys.all()) do
    if k.ue4ss and Key[k.ue4ss] then
        RegisterKeyBind(Key[k.ue4ss], function()
            if settings.get("key") == k.name then ExecuteInGameThread(log.guarded("key", onKey)) end
        end)
    end
end
bind(Key.ESCAPE, "escape", onEscape)
bind(Key.LEFT_MOUSE_BUTTON, "click", onClick)

log.info("%s loaded", require("version"))
