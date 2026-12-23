-- The free and the follow camera, with real keys: at normal speed, paused and in slow motion, after a jump and on the
-- next island. Start 1 records two islands with a crab that keeps running, start 2 watches. Needs a window.
local drive, list = require("drive"), require("list")

if drive.start == 1 then return drive.recordTwoIslands() end

local player, camera, game = require("player"), require("camera"), require("game")
local clip, ended, before = 0, false, nil
local function at(l) return { X = l.X, Y = l.Y, Z = l.Z } end
local function view() return at(game.controller().PlayerCameraManager:GetCameraLocation()) end -- what is really shown
local function yaw() return game.controller().PlayerCameraManager:GetCameraRotation().Yaw end
local function crab() return at(game.replayCrab():K2_GetActorLocation()) end
local function far(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2 + (a.Z - b.Z) ^ 2) end

-- A step that remembers where things are, does `act`, and `wait` seconds later calls check(moved, crab moved);
-- sooner when done(moved) says so (keys and mouse take a second or two to arrive).
local function try(name, act, wait, check, done)
    return { name, function(t)
        if t == 0 then before = { view = view(), crab = crab(), yaw = yaw() } act() return end
        if t < wait and not (done and done(far(view(), before.view))) then return end
        check(far(view(), before.view), far(crab(), before.crab))
        return true
    end }
end
local function moves(what) return function(d) drive.check(d > 500, "W moves the free camera " .. what, string.format("%.0f units", d)) end end
local function holdW() drive.input("KEY W 1000") end
local function near(what)
    return function(_, crabMoved)
        drive.check(far(view(), crab()) < 2000, "it is at the crab " .. what, string.format("%.0f units away, the crab moved %.0f", far(view(), crab()), crabMoved))
    end
end
local function nothing() end
local function flown(d) return d > 1500 end
local function turned() return (yaw() - before.yaw + 180) % 360 - 180 end

drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 3 end },
    { "open", function()
        player.open(list.runs()[1].clips, 1, { onClip = function(i) clip = i camera.start() end, onEnd = function() ended = true camera.stop() end })
        return true
    end },
    { "the first plays", function() return clip == 1 and not player.busy() end, 20 },
    try("follow", nothing, 3, function(d, crabMoved)
        near("from the start")(d, crabMoved)
        drive.check(camera.mode() == "follow", "it starts as the follow camera")
        drive.check(crabMoved > 300 and d > 200, "it goes along with the crab", string.format("%.0f and %.0f units", d, crabMoved))
        drive.shot("follow")
    end),
    try("the wheel changes the distance", function() drive.input("WHEEL DOWN 3") end, 8, function()
        drive.check(far(view(), crab()) > 1100, "farther away", string.format("%.0f units", far(view(), crab())))
        drive.shot("follow_far")
    end, function() return far(view(), crab()) > 1400 end),
    try("turn with the right button", function() drive.input("TURN 1000 0") end, 8, function()
        local d = turned()
        drive.check(math.abs(d) > 20, "the view turns", string.format("%.0f degrees", d))
    end, function() return math.abs(turned()) > 60 end),
    try("look up from below", function() drive.input("TURN 0 m1000") end, 8, function()
        local up = game.controller().PlayerCameraManager:GetCameraRotation().Pitch
        drive.check(up > 20, "the view looks up", string.format("%.0f degrees", up))
        -- (without the ground in the way it would be 500 or more below the crab)
        drive.check(view().Z > crab().Z - 400, "the camera stays above the ground", string.format("%.0f above the crab", view().Z - crab().Z))
        drive.shot("follow_low")
    end),
    { "to the free camera", function() camera.toggle() return drive.check(camera.mode() == "free", "it is the free camera") or true end },
    try("no keys", nothing, 1.5, function(d) drive.check(d < 5, "it stands still by itself", string.format("%.0f units", d)) end),
    try("W", holdW, 8, moves("at normal speed"), flown),
    { "pause", function() player.pause(true) return true end },
    try("W while paused", holdW, 8, function(d, crabMoved)
        moves("while paused")(d)
        drive.check(crabMoved < 1, "the crab stands still", string.format("%.0f units", crabMoved))
        drive.shot("free")
    end, flown),
    { "slow motion", function() player.pause(false) player.speed(0.1) return true end },
    try("W at 0.1x", holdW, 8, moves("at 0.1x"), flown),
    { "jump", function() player.speed(1) before = view() player.jump(8) return true end },
    { "after the jump", function() return not player.busy() end },
    { "still free, at the same place", function()
        drive.check(camera.mode() == "free" and far(view(), before) < 50, "a jump leaves the free camera where it was", string.format("%.0f units", far(view(), before)))
        camera.toggle()
        return true
    end },
    try("follow again", nothing, 2, near("after the jump")),
    { "jump back", function() player.jump(2) return true end },
    { "after it", function() return not player.busy() end },
    try("follow after a jump", nothing, 1, near("after a jump while following")),
    { "next island", function() player.nextClip() return true end },
    { "the second plays", function() return clip == 2 and not player.busy() end, 20 },
    try("follow on the next island", nothing, 2, function(...)
        near("on the next island")(...)
        drive.check(camera.mode() == "follow", "same mode")
        drive.shot("next_island")
    end),
    { "free again", function() camera.toggle() return true end },
    try("W on the next island", holdW, 8, moves("on the next island"), flown),
    { "leave", function() player.close() return true end },
    { "back in the lobby", function() return ended and drive.inLobby() end, 30 },
    { "the lobby is as usual", function(t)
        if t < 2 then return end
        drive.check(not drive.pc().bShowMouseCursor, "no mouse cursor")
        local d = far(at(drive.pc().PlayerCameraManager:GetCameraLocation()), at(drive.pawn():K2_GetActorLocation()))
        return drive.check(d < 3000, "the view is at the player's crab", string.format("%.0f units", d)) or true
    end },
}
