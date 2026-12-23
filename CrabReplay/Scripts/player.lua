--[[
    Plays recordings with Unreal's replay player, one clip (island) after the other, then returns to the lobby.

    What the engine leaves to us: the island's map is not in the recording and is loaded here; and after a jump the
    game's bullet pool is empty, so bullets would not show, and is filled again from the unused bullets.
--]]
local game = require("game")
local log = require("log")
local files = require("files")
local recorder = require("recorder")
local playback = require("playback")
local player = {}

local STEP_MS = 50
local START_TIMEOUT = 15 -- seconds for a clip to start
local REFUSED_AFTER = 4  -- still in the lobby after this many seconds: the engine cannot play the clip
local MAX_FAILURES = 2   -- clips in a row that did not start: then it is not about one bad file
local RUNUP_SPEED = 8
local EARLY_WAIT = 2     -- closed before the replay appeared: wait this long whether it still does

local show       -- what is being watched: { clips, index, callbacks, state, ... }; nil when nothing is
                 -- state: "loading", "playing", "jumping" or "closing"
local looping, hooked = false, false

local function now() return os.clock() end -- (real seconds; on Windows this is not processor time)

-- The replay world's clock: stops while paused, follows the speed.
local function worldSeconds()
    local pc = game.controller()
    return pc and game.statics():GetTimeSeconds(pc) or 0
end

local function setPaused(want)
    local pc = game.controller()
    if pc and game.statics():IsGamePaused(pc) ~= want then game.console("demopause") end -- (it toggles)
end

local function setSpeed(x) game.console("demospeed " .. x) end

-- Puts the unused bullets into the level manager's empty pool. Returns whether it was empty.
local function refill(manager)
    if #manager.PooledProjectiles > 0 then return false end
    local n = 0
    for _, p in ipairs(game.all("CrabProjectile")) do
        if p.bHidden and not p:IsActorBeingDestroyed() then
            n = n + 1
            local _ = manager.PooledProjectiles[n]
            manager.PooledProjectiles[n] = p
        end
    end
    return n > 0
end

-- A jump replaces the level manager, so it is only remembered between jumps.
local manager
local function levelManager()
    if not manager or show.state ~= "playing" then
        manager = nil
        for _, m in ipairs(game.all("CrabLM")) do if not m:IsActorBeingDestroyed() then manager = m end end
    end
    return manager
end

local function mapShown(name)
    local level = game.statics():GetStreamingLevel(game.controller(), FName(name))
    return game.valid(level) and level:IsLevelVisible()
end

local latent = 7300
local function loadMap(name)
    latent = latent + 1
    game.statics():LoadStreamLevel(game.controller(), FName(name), true, false,
        { Linkage = -1, UUID = latent, ExecutionFunction = FName("None"), CallbackTarget = nil })
end

local FAILED = "This replay could not be played"

local function inLobby()
    local state = game.state()
    return state ~= nil and state.islandType == "Lobby"
end

-- Loads clip `index`, or the next one in direction `step` whose file is there; closes when there is none.
local function load(index, step)
    while show.clips[index] and not files.io().size(show.clips[index].file) do
        log.info("the recording of island %s is missing", tostring(show.clips[index].island))
        index = index + step
    end
    local clip = show.clips[index]
    if not clip then return player.close(not show.played and FAILED or nil) end
    if not game.inReplay() and not inLobby() then return player.close() end -- (never disturb a run)
    show.index, show.step, show.state, show.since, show.mapAsked = index, step, "loading", now(), false
    manager = nil
    setPaused(false) -- (a paused world does not go on to the next one)
    game.console("demoplay " .. clip.file:gsub("%.replay$", ""))
end

-- Moves the replay to `start`; from there it runs quickly to `target`.
local function scrub(start, target)
    show.start, show.target = start, target
    manager = nil
    show.state, show.since, show.landed, show.refilled = "jumping", now(), false, false
    setSpeed(1)
    setPaused(false)
    game.console("demoscrub " .. start)
end

local steps = {}

function steps.loading()
    local elapsed = now() - show.since
    local live = game.state()
    if live and not live.replay and live.islandType ~= "Lobby" then return player.close() end -- (a run has started)
    if elapsed > START_TIMEOUT or elapsed > REFUSED_AFTER and live and not live.replay then
        log.info("island %s did not start within %.0f s", tostring(show.clips[show.index].island), elapsed)
        show.failures = show.failures + 1
        if show.failures >= MAX_FAILURES then return player.close(FAILED) end
        return load(show.index + show.step, show.step)
    end
    local pc = game.controller()
    -- (the replay shown before this one can still be there: its world is older than the wait)
    if not (pc and game.inReplay()) or game.statics():GetRealTimeSeconds(pc) > elapsed + 0.1 then return end
    local map = show.clips[show.index].map
    if not show.mapAsked then
        show.mapAsked = true
        loadMap(map)
    elseif mapShown(map) then
        show.played, show.failures = true, 0
        show.callbacks.onClip(show.index)
        -- (at least to its start: the replay has been running without its map until now)
        local first = show.first
        show.first = nil
        if first and first.index == show.index then scrub(playback.jump(first.at, player.length())) else scrub(0, 0) end
    end
end

function steps.playing()
    if not game.inReplay() then return player.close() end
    local m = levelManager()
    if m then refill(m) end
    setPaused(show.paused) -- (where the game was paused while recording, the replay pauses itself)
    if player.position() >= player.length() and not show.paused then player.nextClip() end
end

function steps.jumping()
    if not show.landed then
        local m = levelManager()
        if m and refill(m) or show.refilled then show.landed = true end
        if now() - show.since > 1 then show.landed = true end -- (a jump forward can keep the pool)
        if not show.landed then return end
        show.base, show.baseTime = show.start, worldSeconds()
        setSpeed(RUNUP_SPEED)
    end
    setPaused(false)
    if show.base + worldSeconds() - show.baseTime >= show.target then
        show.state = "playing"
        setSpeed(show.speed)
        setPaused(show.paused)
        log.info("jumped to %.1f s in %.1f s", show.target, now() - show.since)
    end
end

function steps.closing()
    local pc = game.controller()
    -- (a replay asked for just before closing can still appear)
    if game.inReplay() and now() - show.asked > 1 then
        show.asked = now()
        game.console("disconnect")
    end
    if show.early and now() - show.since < EARLY_WAIT then return end
    if pc and not game.inReplay() and game.state() and game.valid(pc.Pawn) then
        local callbacks, message = show.callbacks, show.message
        show = nil
        callbacks.onEnd(message)
    elseif now() - show.since > 10 and not show.forced then
        show.forced = true
        log.info("no way back to the lobby yet; opening it")
        game.console("open /Game/Island/Persistent")
    end
end

-- Plays clips[index] and the ones after it. callbacks: onClip(index) when a clip appears, onEnd(message) back in
-- the lobby; message is nil unless something went wrong. at: the second of the first clip to begin at.
function player.open(clips, index, callbacks, at)
    if show then return end
    show = { clips = clips, callbacks = callbacks, speed = 1, paused = false, failures = 0,
        first = at and { index = index, at = at } }
    recorder.addDriver()
    if not looping then
        looping = true
        LoopInGameThreadWithDelay(STEP_MS, log.guarded("player", function() if show then steps[show.state]() end end))
    end
    if not hooked then
        hooked = true
        -- the first shot after a jump can come before the loop's next step
        RegisterHook("/Script/CrabChampions.CrabLM:MulticastSpawnCosmeticProjectile", log.guarded("refill", function(self)
            if show and show.state ~= "closing" and refill(self:get()) and show.state == "jumping" then show.refilled = true end
        end))
    end
    load(index, 1)
end

function player.isOpen() return show ~= nil end
function player.busy() return show ~= nil and show.state ~= "playing" end
function player.paused() return show ~= nil and show.paused end
function player.index() return show and show.index end
function player.count() return show and #show.clips or 0 end
function player.clip() return show and show.clips[show.index] end
function player.loading() return show ~= nil and show.state == "loading" end
-- Is the current island's world there? (Its map may still be loading.)
function player.hasWorld()
    return show ~= nil and show.state ~= "closing" and (show.state ~= "loading" or show.mapAsked)
end

function player.pause(want)
    if not show then return end
    show.paused = want
    if show.state == "playing" then setPaused(want) end
end

-- Sets the speed, or gives the current one.
function player.speed(x)
    if not show then return 1 end
    if x then
        show.speed = x
        if show.state == "playing" then setSpeed(x) end
    end
    return show.speed
end

function player.length() return show and show.index and show.clips[show.index].length or 0 end

-- Seconds into the clip.
function player.position()
    if not show or show.state == "loading" or show.state == "closing" then return 0 end
    if show.state == "jumping" then return show.target end
    return math.min(player.length(), show.base + worldSeconds() - show.baseTime)
end

function player.jump(seconds)
    if not show or player.busy() then return end
    scrub(playback.jump(seconds, player.length()))
end

function player.nextClip()
    if not show or show.state == "closing" then return end
    if show.index >= #show.clips then return player.close() end
    load(show.index + 1, 1)
end

function player.previousClip()
    if not show or show.state == "closing" then return end
    local index = show.index - 1
    while index > 0 and not files.io().size(show.clips[index].file) do index = index - 1 end
    load(index > 0 and index or show.index, index > 0 and -1 or 1) -- (none before it: this one again)
end

-- Back to the lobby.
function player.close(message)
    if not show or show.state == "closing" then return end
    log.info("leaving the replay (%s)", show.state)
    show.early = show.state == "loading" and not game.inReplay()
    show.state, show.since, show.message, show.asked = "closing", now(), message, now()
    if game.inReplay() then game.console("disconnect") end
end

return player
