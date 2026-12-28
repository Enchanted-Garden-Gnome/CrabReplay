--[[
    Records with Unreal's own replay recorder, one recording at a time. The game ships without the recorder's
    entry in its list of network drivers, and then recording silently does nothing, so the entry is added first.
--]]
local game = require("game")
local log = require("log")
local settings = require("settings")
local files = require("files")
local recorder = {}

local DRIVER = "/Script/Engine.DemoNetDriver"
local EAGER_HZ, EAGER_MS = 1000, 500 -- see recorder.start
local PAUSE_MS = 50
local ALMOST_NOTHING = 1e-6
local eager = false -- every frame is recorded just now, see recorder.start
local startedAt, lastSeen -- world time in seconds; nil when not recording

-- Makes the engine able to record and play. Needed once per start of the game.
function recorder.addDriver()
    for _, engine in ipairs(game.all("GameEngine")) do
        local list = engine.NetDriverDefinitions
        for i = 1, #list do if list[i].DefName:ToString() == "DemoNetDriver" then return end end
        local n = #list + 1
        local _ = list[n] -- (reading past the end adds an entry)
        list[n].DefName = FName("DemoNetDriver")
        list[n].DriverClassName = FName(DRIVER)
        list[n].DriverClassNameFallback = FName(DRIVER)
    end
end

-- Is the engine recording right now?
function recorder.active()
    local pc = game.controller()
    local world = pc and pc:GetWorld()
    return world ~= nil and world:IsValid() and game.valid(world.DemoNetDriver)
end

-- How many events of a kind the engine sends at once: the default of 2 loses most pellets of a shotgun shot. It counts
-- for playing with friends, too, so it is only raised while recording.
local LIMIT = "net.MaxRPCPerNetUpdate"
local usualLimit -- nil while it is not raised
local function raiseLimit()
    if usualLimit then return end
    usualLimit = game.kismet():GetConsoleVariableIntValue(LIMIT)
    game.console(LIMIT .. " 10000")
end
local function resetLimit()
    if not usualLimit or not game.controller() then return end -- (without a player there is no console: later)
    game.console(LIMIT .. " " .. usualLimit)
    usualLimit = nil
end

local function begin(name, hz)
    recorder.addDriver()
    raiseLimit()
    game.console("demo.RecordHz " .. hz)
    -- One piece per recording. The engine would cut it every 10 s and add a full snapshot every 30 s, and for some
    -- seconds after a jump it does not load the next piece: the picture would stand still there. A jump without
    -- snapshots replays everything from the start, at more than 1000 times the speed.
    game.console("localReplay.ChunkUploadDelayInSeconds 1000000")
    game.console("demo.EnableCheckpoints 0")
    -- The recorder adds an invisible spectator to the game's players. The game would then make more enemies and
    -- split crystals as if two were playing, so the list is put back at once.
    local players = game.players()
    game.console("demorec " .. name)
    if #game.players() ~= #players then game.setPlayers(players) end
    return recorder.active()
end

-- The recorder's spectator counts as a player who leaves, and the game would write "has left the game" in the chat.
-- Without its player state there is nobody to write about.
local function silence()
    local own = game.controller()
    for _, pc in ipairs(own and game.all("PlayerController") or {}) do
        local state = pc.PlayerState
        if pc:GetAddress() ~= own:GetAddress() and game.valid(state) and state.bOnlySpectator then
            pc.PlayerState = nil
            state:K2_DestroyActor()
        end
    end
end

local function stop()
    local ok, err = pcall(silence)
    if not ok then log.info("the recorder's player state stays: %s", tostring(err)) end
    game.console("demostop") -- (whatever happens)
end

-- The folder for recordings only exists after a first recording: make a tiny one, once, in the lobby.
function recorder.prepare()
    if files.ready() then return end
    if not begin("crabreplay_first", settings.get("snapshotsPerSecond")) then
        resetLimit()
        return log.info("the folder for recordings could not be made: no recording")
    end
    ExecuteInGameThreadWithDelay(500, log.guarded("prepare", function()
        if not startedAt then
            stop()
            resetLimit()
        end
        ExecuteInGameThreadWithDelay(1000, log.guarded("prepare", function()
            files.io().remove("crabreplay_first.replay")
            log.info("the folder for recordings is %s", files.ready() and "ready" or "missing")
        end))
    end))
end

-- The recorder's clock goes on while the game is paused (e.g. by its menu): the replay would stand still for as long,
-- and end too early by as much. So while it is paused, its frames are made to last almost no time.
local usual, looping
local function followPause()
    if not startedAt then resetLimit() end
    local pc = game.controller()
    local world = pc and pc:GetWorld()
    local settings = world and world:IsValid() and world.PersistentLevel.WorldSettings
    if not game.valid(settings) then return end
    local paused = startedAt ~= nil and game.valid(settings.PauserPlayerState)
    local stopped = settings.MaxUndilatedFrameTime <= ALMOST_NOTHING * 2
    if paused and not stopped then
        usual = { settings.MinUndilatedFrameTime, settings.MaxUndilatedFrameTime }
        settings.MinUndilatedFrameTime, settings.MaxUndilatedFrameTime = ALMOST_NOTHING, ALMOST_NOTHING
    elseif stopped and not paused and usual then
        settings.MinUndilatedFrameTime, settings.MaxUndilatedFrameTime = usual[1], usual[2]
    end
end

-- Uses the rate from the settings; call it when that has changed, also in the middle of a recording.
function recorder.useRate()
    if startedAt and not eager then game.console("demo.RecordHz " .. settings.get("snapshotsPerSecond")) end
end

-- Starts recording into this file ("name.replay"); false if the engine does not record.
-- Shots fired before the first snapshot are lost, so for a moment every frame gets one.
function recorder.start(file)
    if not begin((file:gsub("%.replay$", "")), EAGER_HZ) then
        resetLimit()
        return false
    end
    eager = true
    ExecuteInGameThreadWithDelay(EAGER_MS, log.guarded("recorder", function()
        eager = false
        recorder.useRate()
    end))
    startedAt = game.worldTime()
    lastSeen = startedAt
    if not looping then
        looping = true
        LoopInGameThreadWithDelay(PAUSE_MS, log.guarded("pause", followPause))
    end
    return true
end

-- Call often while recording. False when the engine has stopped by itself.
function recorder.check()
    if not startedAt then return true end
    if not recorder.active() then return false end
    lastSeen = game.worldTime() or lastSeen
    return true
end

-- Seconds since the recording began, or nil.
function recorder.elapsed()
    local now = startedAt and game.worldTime()
    return now and now - startedAt or nil
end

function recorder.recording() return startedAt ~= nil end

-- Stops; returns the recording's length in seconds.
function recorder.stop()
    if not startedAt then return 0 end
    if recorder.check() then stop() end
    local length = lastSeen - startedAt
    startedAt = nil
    resetLimit()
    return length
end

return recorder
