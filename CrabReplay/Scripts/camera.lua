--[[
    The camera for watching replays.
      follow: circles the crab; the mouse wheel changes the distance.
      free:   flies, with the keys from the settings (W/A/S/D, Q/E for down/up, Shift for faster).
    In both, holding the right mouse button and moving the mouse turns the view. It moves in real time, so it works
    while the replay is paused or slowed down. The mouse cursor stays visible, for the controls on screen.

    The view comes from an actor of our own. A jump or a new island can take it away; the next step makes a new one
    at the same place.
--]]
local game = require("game")
local log = require("log")
local settings = require("settings")
local camera = {}

local SPEED, FAST = 2500, 3         -- units per second, and how much faster with Shift
local TURN = 0.6                    -- degrees per unit of mouse movement
local EASE, GLIDE = 18, 10          -- how quickly the view catches up with the aim and with the crab (per second)
local NEAR, FAR, NOTCH = 300, 4000, 1.15 -- follow distance, and what one step of the wheel does to it
local GAP = 40                      -- it keeps this far from walls and the ground
local HEAD = 80                     -- the follow camera looks this far above the crab's middle

local on = false
local looping = false
local mode, distance = "follow", 1000
local place                         -- where the camera is; nil until the crab of a new island is there
local pitch, yaw = -15, 0           -- where the mouse aims
local shownPitch, shownYaw = -15, 0 -- where the view is now
local lastTime
local actorAddress                  -- of the camera actor made last (never the object itself: see game.lua)

local mouseShown = true

-- plus, minus: controls from the settings
local function held(pc, control) return pc:IsInputKeyDown(game.key(settings.get(control))) end
local function axis(pc, plus, minus) return (held(pc, plus) and 1 or 0) - (held(pc, minus) and 1 or 0) end

local function takeMouse(pc)
    StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_GameAndUIEx(pc, nil, 0, true) -- (true: a hidden cursor while turning, or it would stop at the edge of the screen)
    pc:SetIgnoreMoveInput(true)
    pc:SetIgnoreLookInput(true)
    pc.bShouldPerformFullTickWhenPaused = true -- (or a paused replay would not show the camera's movement)
    pc.bShowMouseCursor = mouseShown
end

-- Our camera actor, made anew if it is gone.
local function actor(pc)
    local view = pc:GetViewTarget()
    if game.valid(view) and view:GetAddress() == actorAddress then return view end
    local transform = {
        Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
        Translation = place,
        Scale3D = { X = 1, Y = 1, Z = 1 },
    }
    local class = StaticFindObject("/Script/Engine.CameraActor")
    view = game.statics():BeginDeferredActorSpawnFromClass(pc, class, transform, 1, nil)
    game.statics():FinishSpawningActor(view, transform)
    view.CameraComponent.bConstrainAspectRatio = false -- (no black bars on wide screens)
    actorAddress = view:GetAddress()
    pc:SetViewTargetWithBlend(view, 0, 0, 0, false)
    takeMouse(pc)
    return view
end

local function turn(pc, dt)
    if pc:IsInputKeyDown(game.key("RightMouseButton")) then
        local dx, dy = {}, {}
        pc:GetInputMouseDelta(dx, dy)
        local by = TURN * settings.get("turnSpeed") / 100
        yaw = yaw + (dx.DeltaX or 0) * by
        pitch = math.max(-89, math.min(89, pitch + (dy.DeltaY or 0) * by))
    end
    local k = math.min(1, EASE * dt)
    shownYaw = shownYaw + (yaw - shownYaw) * k
    shownPitch = shownPitch + (pitch - shownPitch) * k
end

-- The place at the follow distance behind the crab, or nearer when the island is in the way (0: only things
-- that never move; enemies and bullets must not push it around).
local NONE = { R = 0, G = 0, B = 0, A = 0 }
local function behind(pc, crab)
    local c = crab:K2_GetActorLocation()
    local p, y = math.rad(shownPitch), math.rad(shownYaw)
    local dx, dy, dz = -math.cos(p) * math.cos(y), -math.cos(p) * math.sin(y), -math.sin(p)
    local function at(d) return { X = c.X + dx * d, Y = c.Y + dy * d, Z = c.Z + HEAD + dz * d } end
    local hit = {}
    if game.kismet():LineTraceSingleForObjects(pc, at(0), at(distance + GAP), { 0 }, false, { crab }, 0, hit, true, NONE, NONE, 0) then
        return at(math.max(0, hit.Distance - GAP))
    end
    return at(distance)
end

local function follow(pc, dt, crab)
    if pc:WasInputKeyJustPressed(game.key("MouseScrollUp")) then distance = math.max(NEAR, distance / NOTCH) end
    if pc:WasInputKeyJustPressed(game.key("MouseScrollDown")) then distance = math.min(FAR, distance * NOTCH) end
    if not crab then return end -- (stay where it was last)
    local want = behind(pc, crab)
    local k = math.min(1, GLIDE * dt)
    for axisName, v in pairs(want) do place[axisName] = place[axisName] + (v - place[axisName]) * k end
end

local function fly(pc, dt)
    local forward, side, up = axis(pc, "flyForward", "flyBack"), axis(pc, "flyRight", "flyLeft"), axis(pc, "flyUp", "flyDown")
    local speed = SPEED * settings.get("flySpeed") / 100 * (held(pc, "flyFaster") and FAST or 1) * dt
    local y = math.rad(shownYaw)
    place.X = place.X + (math.cos(y) * forward - math.sin(y) * side) * speed
    place.Y = place.Y + (math.sin(y) * forward + math.cos(y) * side) * speed
    place.Z = place.Z + up * speed
end

local function step()
    if not on or not game.inReplay() then lastTime = nil return end
    local pc = game.controller()
    if not pc then return end
    local now = os.clock() -- (real seconds; see player.lua)
    local dt = lastTime and math.min(now - lastTime, 0.1) or 0
    lastTime = now

    local crab = game.replayCrab()
    if not place then
        if not crab then return end
        yaw, pitch = crab:K2_GetActorRotation().Yaw, -15
        shownYaw, shownPitch = yaw, pitch
        place = behind(pc, crab)
    end
    local view = actor(pc)
    turn(pc, dt)
    if mode == "follow" then follow(pc, dt, crab) else fly(pc, dt) end
    view:K2_SetActorLocation(place, false, {}, false)
    view:K2_SetActorRotation({ Pitch = shownPitch, Yaw = shownYaw, Roll = 0 }, false)
end

-- Call when an island appears: puts the camera behind its crab, in the mode used last.
function camera.start()
    on, place, actorAddress = true, nil, nil
    if not looping then
        looping = true
        LoopInGameThreadWithDelay(1, log.guarded("camera", step)) -- (1 ms: every frame)
    end
end

-- Call back in the lobby. (The game sets up its own view and mouse there.)
function camera.stop() on, place, mode, distance, mouseShown = false, nil, "follow", 1000, true end

function camera.mode() return mode end

function camera.toggle() mode = mode == "follow" and "free" or "follow" end

-- Shows or hides the mouse cursor.
function camera.showMouse(shown)
    mouseShown = shown
    local pc = game.controller()
    if on and pc and game.inReplay() then takeMouse(pc) end
end

return camera
