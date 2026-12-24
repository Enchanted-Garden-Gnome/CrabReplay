--[[
    Plays recordings with Unreal's replay player, one clip (island) after the other, then returns to the lobby.

    What the engine leaves to us: the island's map is not in the recording and is loaded here; and after a jump the
    game's bullet pool is empty, so bullets would not show, and is filled again from the unused bullets.

    While an island is watched, it is noted where everything is (moves.lua). Dragging on the timeline shows the moments
    noted with stand-ins (puppets.lua), and the others with quick jumps.
--]]
local game = require("game")
local log = require("log")
local files = require("files")
local recorder = require("recorder")
local playback = require("playback")
local library = require("library")
local moves = require("moves")
local scout = require("scout")
local puppets = require("puppets")
local player = {}

local STEP_MS = 50
local START_TIMEOUT = 15 -- seconds for a clip to start
local REFUSED_AFTER = 4  -- still in the lobby after this many seconds: the engine cannot play the clip
local MAX_FAILURES = 2   -- clips in a row that did not start: then it is not about one bad file
local RUNUP_SPEED = 8
local PREVIEW_SPEED = 0.1 -- how fast the replay runs under a preview (a paused one would not jump)
local STAND_STILL = 0.0001 -- the same while stand-ins are shown (faster, and an explosion could appear)
local NOTE_EVERY = 0.08  -- seconds of the replay between two notes of where everything is
local NOTE_REST = 8      -- and at least this many times as long as the last note took, to keep the frame rate up
local LONGEST_REST = 0.15 -- (the first note of an island takes long; that must not leave a hole)
local GLIDE = 20         -- how quickly the picture follows the mouse while dragging (per second)
local JUMP_WAIT = 1      -- a jump without a sign of having happened: go on after this many seconds
local SEARCH_WAIT = 0.05 -- seconds before looking for unused bullets again when there were none
local EARLY_WAIT = 2     -- closed before the replay appeared: wait this long whether it still does

local show       -- what is being watched: { clips, index, callbacks, state, ... }; nil when nothing is
                 -- state: "loading", "playing", "jumping", "previewing", "gliding" or "closing"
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

-- Puts the unused bullets into the level manager's empty pool. Returns whether it was empty and there were any.
-- In a big fight all bullets are in use and every shot asks; searching each time took seconds.
local foundNone = {} -- { manager = its address, time }
local function refill(manager)
    if #manager.PooledProjectiles > 0 then return false end
    local address = manager:GetAddress()
    if foundNone.manager == address and now() - foundNone.time < SEARCH_WAIT then return false end
    local n = 0
    for _, p in ipairs(game.all("CrabProjectile")) do
        if p.bHidden and not p:IsActorBeingDestroyed() then
            n = n + 1
            local _ = manager.PooledProjectiles[n]
            manager.PooledProjectiles[n] = p
        end
    end
    foundNone = n == 0 and { manager = address, time = now() } or {}
    return n > 0
end

-- The level manager. Never keep it: a jump replaces it, and using the old one crashes the game.
local function levelManager()
    local manager
    for _, m in ipairs(game.all("CrabLM")) do if not m:IsActorBeingDestroyed() then manager = m end end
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

-- The notes of the island watched until now go into their file.
local function keepMoves()
    if show.moves and show.moves.changed then
        local name = library.movesFile(show.clips[show.index].file)
        if not files.writeMoves(name, show.moves:text()) then log.info("%s could not be written", name) end
    end
    show.moves, show.fresh = nil, nil
end

-- Takes the stand-ins away, if there are any.
local function endGlide()
    if show.state ~= "gliding" then return end
    if game.inReplay() then puppets.stop() else puppets.forget() end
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
    endGlide()
    keepMoves()
    show.moves = moves.read(files.readMoves(library.movesFile(clip.file))) or moves.new()
    scout.forget()
    show.index, show.step, show.state, show.since, show.mapAsked = index, step, "loading", now(), false
    setPaused(false) -- (a paused world does not go on to the next one)
    game.console("demoplay " .. clip.file:gsub("%.replay$", ""))
end

-- Moves the replay to `start`; from there it runs quickly to `target`.
local function scrub(start, target)
    local m = levelManager()
    show.old = m and m:GetAddress() -- (still there until the engine gets to the jump)
    show.start, show.target = start, target
    show.moves:cut()
    scout.forget()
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
        show.first, show.opening = nil, true
        if first and first.index == show.index then scrub(playback.jump(first.at, player.length())) else scrub(0, 0) end
    end
end

function steps.playing()
    if not game.inReplay() then return player.close() end
    setPaused(show.paused) -- (where the game was paused while recording, the replay pauses itself)
    if player.position() >= player.length() and not show.paused then player.nextClip() end
end

function steps.jumping()
    if not show.landed then
        local m = levelManager()
        if m and m:GetAddress() ~= show.old and refill(m) or show.refilled then show.landed = true end
        if now() - show.since > JUMP_WAIT then show.landed = true end -- (a jump forward can keep the pool)
        if not show.landed then return end
        show.base, show.baseTime = show.start, worldSeconds()
        setSpeed(RUNUP_SPEED)
    end
    setPaused(false)
    if show.base + worldSeconds() - show.baseTime >= show.target then
        show.state, show.opening = "playing", false
        setSpeed(show.speed)
        setPaused(show.paused)
        log.info("jumped to %.1f s in %.1f s", show.target, now() - show.since)
    end
end

-- Previews: jumps without the run-up, so without the bullets in the air, one after the other. A jump makes a new crab.
-- (In between the game may not look like a replay for a moment.)
function steps.previewing()
    local crab = game.replayCrab()
    if show.shown ~= show.asked then
        if not crab then show.gone = true end
        local there = crab and (show.gone or crab:GetAddress() ~= show.crab)
        if not there and now() - show.since < JUMP_WAIT then return end
        show.shown = show.asked
    end
    if show.moves:known(show.target) then
        setSpeed(STAND_STILL)
        puppets.start(show.moves)
        show.state, show.glideAt, show.glideTime = "gliding", show.from or show.target, now()
        show.glided = false -- (nothing has been shown yet)
        show.from = nil
        return
    end
    show.from = nil
    local second = math.floor(show.target) -- (all the engine's jump command takes)
    if second == show.shown then return end
    show.asked, show.since, show.crab, show.gone = second, now(), crab and crab:GetAddress(), false
    game.console("demoscrub " .. second)
end

-- Moments that have been noted: the replay stands still, and stand-ins glide to the moment asked for. Once a frame, as
-- moving hundreds of things takes a while.
local function glide()
    if not game.inReplay() then return player.close() end
    if not show.moves:known(show.target) then
        puppets.stop()
        scout.forget()
        show.state, show.asked, show.shown = "previewing", nil, nil
        setSpeed(PREVIEW_SPEED)
        return steps.previewing()
    end
    local dt = now() - show.glideTime
    show.glideTime = now()
    local at = show.glideAt + (show.target - show.glideAt) * (1 - math.exp(-GLIDE * dt))
    if math.abs(show.target - at) < 0.01 or not show.moves:known(at) then at = show.target end -- (it skips holes)
    show.glideAt, show.glided = at, true
    puppets.show(show.moves:at(at), at)
end

-- Notes where everything is while the replay plays; nothing where that is known already.
-- (The replay moves everything before its clock goes on, so what is seen in one frame belongs to the next one's time.)
local function takeNotes()
    local at = player.position()
    if at == show.lastAt then return end -- (paused, or at the end)
    show.lastAt = at
    if show.fresh then
        if at > show.freshAt and at - show.freshAt < 1 then show.moves:add(at, show.fresh) end
        show.fresh = nil
    end
    if show.paused or at < show.nextAt and at > show.nextAt - 1 or now() < show.nextTime then return end
    if not show.moves:wants(at + 0.001) then return show.moves:cut() end
    local began = now()
    show.fresh, show.freshAt = scout.note(show.moves), at
    show.nextAt, show.nextTime = at + NOTE_EVERY, now() + math.min((now() - began) * NOTE_REST, LONGEST_REST)
end

function steps.gliding() end -- (see everyFrame)

local function everyFrame()
    if not show then return end
    if show.state == "gliding" then glide()
    elseif show.state == "playing" and game.inReplay() then takeNotes()
    else show.fresh = nil end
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
    show = { clips = clips, callbacks = callbacks, speed = 1, paused = false, failures = 0, nextAt = 0, nextTime = 0,
        first = at and { index = index, at = at } }
    recorder.addDriver()
    if not looping then
        looping = true
        LoopInGameThreadWithDelay(STEP_MS, log.guarded("player", function() if show then steps[show.state]() end end))
        LoopInGameThreadWithDelay(1, log.guarded("positions", everyFrame)) -- (1 ms: every frame)
    end
    if not hooked then
        hooked = true
        -- the first shot after a jump can come before the loop's next step
        RegisterHook("/Script/CrabChampions.CrabLM:MulticastSpawnCosmeticProjectile", log.guarded("refill", function(self)
            if not show or show.state == "closing" then return end
            local m = self:get()
            if refill(m) and show.state == "jumping" and m:GetAddress() ~= show.old then show.refilled = true end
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
-- Is it on its way to the first picture of an island?
function player.opening() return show ~= nil and (show.state == "loading" or show.opening == true) end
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
    if show.state == "jumping" or show.state == "previewing" or show.state == "gliding" then return show.target end
    return math.min(player.length(), show.base + worldSeconds() - show.baseTime)
end

function player.jump(seconds)
    if not show or player.busy() then return end
    scrub(playback.jump(seconds, player.length()))
end

-- Shows this moment quickly; call it as often as the mouse moves. Ends with letGo.
function player.preview(seconds)
    if not show or show.state ~= "playing" and show.state ~= "previewing" and show.state ~= "gliding" then return end
    if show.state == "playing" then
        show.from = player.position()
        show.state, show.asked, show.shown = "previewing", nil, nil
        setSpeed(PREVIEW_SPEED)
        setPaused(false)
    end
    local _, target = playback.jump(seconds, player.length())
    show.target = target
    steps[show.state]()
end

-- Is the picture of the moment asked for last on screen?
function player.previewed()
    if show and show.state == "gliding" then return show.glideAt == show.target and show.glided end
    return show ~= nil and show.state == "previewing" and show.shown == show.asked and show.shown == math.floor(show.target)
end

-- After previewed(): a whole jump to that moment, with its bullets.
function player.letGo()
    if not player.previewed() then return end
    endGlide()
    scrub(playback.jump(show.target, player.length()))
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
    endGlide()
    keepMoves()
    show.early = show.state == "loading" and not game.inReplay()
    show.state, show.since, show.message, show.asked = "closing", now(), message, now()
    if game.inReplay() then game.console("disconnect") end
end

return player
