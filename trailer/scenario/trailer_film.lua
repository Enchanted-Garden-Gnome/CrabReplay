-- Films the replay from the outside, for the trailer: moments of the recorded fights with hand-made, smooth camera
-- paths. It plays them with the mod's own player; only the camera's path is written here instead of flown by hand.
-- Use with REUSE=<the folder with the recorded fights>.
local drive, list = require("drive"), require("list")
local player, game = require("player"), require("game")
local rad, cos, sin = math.rad, math.cos, math.sin

local clips, shot, shotStart, onClip
local centre, address, last, base
local function smooth(k) k = math.max(0, math.min(1, k)) return k * k * (3 - 2 * k) end
local function mix(a, b, k) return a + (b - a) * k end
local function at(l) return { X = l.X, Y = l.Y, Z = l.Z } end

-- What the camera looks at: the crab, drawn a little towards the enemies around it.
local function subject(pull)
    local crab = game.replayCrab()
    if not crab then return centre end
    local c, x, y, z, n = at(crab:K2_GetActorLocation()), 0, 0, 0, 0
    for _, e in ipairs(game.all("CrabEnemyC")) do
        if not e:IsActorBeingDestroyed() and not e.bIsEliminated then
            local l = e:K2_GetActorLocation()
            if (l.X - c.X) ^ 2 + (l.Y - c.Y) ^ 2 < 3000 ^ 2 then x, y, z, n = x + l.X, y + l.Y, z + l.Z, n + 1 end
        end
    end
    if n > 0 then c = { X = mix(c.X, x / n, pull), Y = mix(c.Y, y / n, pull), Z = mix(c.Z, z / n, pull * 0.3) } end
    return c
end

local NONE = { R = 0, G = 0, B = 0, A = 0 }
local function free(pc, from, to) -- as far as nothing of the island is in between
    local hit = {}
    if game.kismet():LineTraceSingleForObjects(pc, from, to, { 0 }, false, {}, 0, hit, true, NONE, NONE, 0) then
        local d = math.sqrt((to.X - from.X) ^ 2 + (to.Y - from.Y) ^ 2 + (to.Z - from.Z) ^ 2)
        return math.max(0.2, (hit.Distance - 60) / d)
    end
    return 1
end

local reach = 1
local function film()
    if not shot or player.busy() or not game.inReplay() then last = nil return end
    local pc = game.controller()
    local now = os.clock()
    local dt = last and math.min(now - last, 0.1) or 0
    if not shotStart then
        shotStart, centre, reach = now, subject(shot.pull or 0.3), 1
        base = shot.yaw + game.replayCrab():K2_GetActorRotation().Yaw
        drive.log("CLIP %s start", shot.name)
    end
    last = now
    local want, k = subject(shot.pull or 0.3), 1 - math.exp(-2.5 * dt)
    centre = { X = mix(centre.X, want.X, k), Y = mix(centre.Y, want.Y, k), Z = mix(centre.Z, want.Z, k) }
    local p = smooth((now - shotStart) / shot.seconds * 0.9 + 0.05) -- (already moving when it starts)
    local yaw, pitch, far = rad(base + shot.turn * p), rad(mix(shot.pitch[1], shot.pitch[2], p)), mix(shot.far[1], shot.far[2], p)
    local target = { X = centre.X, Y = centre.Y, Z = centre.Z + 90 }
    local function place(d) return { X = target.X - cos(pitch) * cos(yaw) * d, Y = target.Y - cos(pitch) * sin(yaw) * d, Z = target.Z - sin(pitch) * d } end
    local clear = free(pc, target, place(far))
    reach = mix(reach, clear, clear < reach and math.min(1, 8 * dt) or 1 - math.exp(-1.2 * dt))
    local view = pc:GetViewTarget()
    if not (game.valid(view) and view:GetAddress() == address) then
        local transform = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = place(far), Scale3D = { X = 1, Y = 1, Z = 1 } }
        view = game.statics():BeginDeferredActorSpawnFromClass(pc, StaticFindObject("/Script/Engine.CameraActor"), transform, 1, nil)
        game.statics():FinishSpawningActor(view, transform)
        view.CameraComponent.bConstrainAspectRatio = false
        address = view:GetAddress()
        pc:SetViewTargetWithBlend(view, 0, 0, 0, false)
        pc.bShouldPerformFullTickWhenPaused = true
        pc.bShowMouseCursor = false
    end
    view.CameraComponent.FieldOfView = shot.fov or 80
    view:K2_SetActorLocation(place(far * reach), false, {}, false)
    view:K2_SetActorRotation({ Pitch = math.deg(pitch), Yaw = math.deg(yaw), Roll = 0 }, false)
    local crab = game.replayCrab() -- (no name tag, as with the H key)
    local tag = crab and crab.PlayerNameWC
    local widget = game.valid(tag) and tag:GetUserWidgetObject()
    if game.valid(widget) then widget:SetRenderOpacity(0) end
end
LoopInGameThreadWithDelay(1, function() local ok, err = pcall(film) if not ok then drive.log("film: %s", tostring(err)) end end)

-- clip: which island of the run; from: seconds into it; turn, pitch, far: the path around the crab; freeze: paused.
local SHOTS = {
    { name = "logo", clip = 1, from = 7, seconds = 7, speed = 1, yaw = 150, turn = 80, pitch = { -12, -22 }, far = { 900, 1700 } },
    { name = "slow1", clip = 1, from = 9, seconds = 8, speed = 0.25, yaw = 200, turn = 90, pitch = { -8, -14 }, far = { 700, 800 }, pull = 0.15 },
    { name = "freeze1", clip = 1, from = 11, seconds = 6, freeze = true, yaw = 120, turn = 200, pitch = { -10, -18 }, far = { 800, 1000 } },
    { name = "fly2", clip = 2, from = 7, seconds = 7, speed = 1, yaw = 180, turn = -110, pitch = { -35, -10 }, far = { 3200, 1000 } },
    { name = "slow2", clip = 2, from = 10, seconds = 8, speed = 0.25, yaw = 140, turn = 100, pitch = { -8, -16 }, far = { 700, 900 }, pull = 0.15 },
    { name = "freeze2", clip = 2, from = 12, seconds = 6, freeze = true, yaw = 90, turn = -200, pitch = { -8, -20 }, far = { 900, 1100 } },
    { name = "orbit2", clip = 2, from = 15, seconds = 7, speed = 1, yaw = 180, turn = 90, pitch = { -18, -14 }, far = { 1300, 1100 } },
    { name = "fly3", clip = 3, from = 6, seconds = 7, speed = 1, yaw = 200, turn = 110, pitch = { -40, -12 }, far = { 3400, 1000 } },
    { name = "slow3", clip = 3, from = 9, seconds = 8, speed = 0.25, yaw = 160, turn = -100, pitch = { -8, -14 }, far = { 700, 850 }, pull = 0.15 },
    { name = "freeze3", clip = 3, from = 11, seconds = 6, freeze = true, yaw = 90, turn = 200, pitch = { -8, -20 }, far = { 900, 1100 } },
    { name = "rise3", clip = 3, from = 13, seconds = 9, speed = 1, yaw = 180, turn = 60, pitch = { -14, -45 }, far = { 1000, 4200 } },
}

local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 4 end },
    { "open", function()
        clips = {}
        for _, c in ipairs(list.runs()[1].clips) do if c.map and (c.length or 0) > 10 then clips[#clips + 1] = c end end
        for i, c in ipairs(clips) do drive.log("clip %d: island %d, %s, %.0f s", i, c.island, c.map, c.length) end
        player.open(clips, 1, { onClip = function(i) onClip = i end, onEnd = function(m) drive.log("ended: %s", tostring(m)) end })
        return true
    end },
}
local only = drive.options.ONLY
for _, s in ipairs(SHOTS) do
    if clips == nil and (not only or ("," .. only .. ","):find("," .. s.name .. ",", 1, true)) then
        steps[#steps + 1] = { "go to " .. s.name, function()
            if onClip == s.clip and not player.busy() then return true end
            if not onClip or player.busy() then return end
            player.pause(false) player.speed(1)
            if onClip < s.clip then player.nextClip() else player.previousClip() end
        end, 40 }
        steps[#steps + 1] = { "jump", function(t)
            if t == 0 then
                player.pause(false) player.speed(s.speed or 1)
                if s.freeze then player.pause(true) end
                player.jump(math.max(0, math.min(s.from, player.length() - s.seconds * (s.freeze and 0 or s.speed) - 1.5)))
            end
            return t >= 0.5 and not player.busy()
        end, 20 }
        steps[#steps + 1] = { "film", function() shot, shotStart = s, nil return true end }
        steps[#steps + 1] = { "wait", function()
            if not shotStart or os.clock() - shotStart < s.seconds then return end
            drive.log("CLIP %s end, clip at %.1f, crab %s", s.name, player.position(), tostring(game.replayCrab() ~= nil))
            shot = nil
            player.pause(false)
            return true
        end, 25 }
    end
end
steps[#steps + 1] = { "done", function() return drive.check(player.isOpen(), "filmed everything") or true end }
drive.run(steps)
