-- Dragging on the timeline, through the mod's own controls with a simulated mouse. Uses recordings made before
-- (REUSE), of island ISLAND (default: the first of the run); off-screen, for the pictures.
-- JUMPS=n: instead of dragging, n jumps right after a fight has emptied the bullet pool, which crashed version 1.0.0.
local drive, list = require("drive"), require("list")
local player, camera, bar, game, ui = require("player"), require("camera"), require("bar"), require("game"), require("ui")
require("settings").read(nil)

local clip
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do
    if not clip and c.map and (c.length or 0) > 20 and (not drive.options.ISLAND or c.island == tonumber(drive.options.ISLAND)) then clip = c end
end end
if not clip then return drive.finish(false, "there is no such recording") end

local held, part = false, 0 -- the mouse: is the button down, and where on the timeline (0 to 1)
function game.keyDown(_, name) return name == "LeftMouseButton" and held end
function ui.mouse()
    local t = bar.timeline()
    return t.x + t.w * part, t.y + t.h / 2
end
local asked, searches = 0, 0
local console, all = game.console, game.all
function game.console(command) if command:find("demoscrub", 1, true) then asked = asked + 1 end return console(command) end
function game.all(class) if class == "CrabProjectile" then searches = searches + 1 end return all(class) end
local function shot(name) drive.log("SHOT %s", name) console("shot showui") end -- (drive.shot is for a run)

local function ownView()
    local pc = game.controller()
    local v = pc and pc:GetViewTarget()
    return game.valid(v) and v:GetFullName():find("CameraActor", 1, true) ~= nil
end
local function flying()
    local n = 0
    for _, p in ipairs(all("CrabProjectile")) do if not p.bHidden then n = n + 1 end end
    return n
end
local onFrame
LoopInGameThreadWithDelay(1, function()
    if not onFrame then return end
    local ok, err = pcall(onFrame)
    if not ok then onFrame = nil drive.check(false, "a frame of the test", tostring(err)) end
end)

local opened = false
local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function()
        drive.log("island %d: %.0f s, %.1f MB", clip.island, clip.length, clip.size / 1e6)
        bar.start()
        player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() bar.stop() opened = false end })
        return true
    end },
    { "it plays", function() return opened and not player.busy() end, 30 },
}
local function add(name, f, seconds) steps[#steps + 1] = { name, f, seconds } end

for i = 1, tonumber(drive.options.JUMPS) or 0 do
    local began
    add("jump " .. i, function(t)
        if t == 0 then
            for _, m in ipairs(all("CrabLM")) do if not m:IsActorBeingDestroyed() then m.PooledProjectiles:Empty() end end
            began, searches = os.clock(), 0
            player.jump(i * 17 % math.floor(clip.length - 2))
            onFrame = function() if not player.busy() then onFrame = nil began = os.clock() - began end end
            return
        end
        if onFrame then return end
        drive.check(began < 2, string.format("jump to %d s", i * 17 % math.floor(clip.length - 2)), string.format("%.1f s, %d searches", began, searches))
        return true
    end, 15)
end

if not drive.options.JUMPS then
    local frames, noView, noCrab, covers, before = 0, 0, 0, 0, 0
    add("drag to the end and back", function(t)
        if t == 0 then
            local start = os.clock()
            before, held, part = asked, true, 0.02
            onFrame = function()
                local at = (os.clock() - start) / 4
                part = 0.02 + 0.93 * (at < 1 and at or math.max(0, 2 - at))
                if at > 1.55 then part = 0.02 + 0.93 * 0.45 end -- (rests in the middle)
                frames = frames + 1
                if not ownView() then noView = noView + 1 end
                if not game.replayCrab() and player.position() > 1.5 then noCrab = noCrab + 1 end -- (it is not there from the first moment)
                if frames % 10 == 0 and (ui.shown("cover") or ui.shown("still")) then covers = covers + 1 end
                if at >= 2 then onFrame = nil end
            end
            return
        end
        if onFrame then return end
        drive.check((asked - before) / 6.2 >= 2, "previews", string.format("%.1f a second", (asked - before) / 6.2))
        drive.check(noView == 0, "the camera stays", string.format("missing in %d of %d frames", noView, frames))
        drive.check(noCrab == 0, "the crab is there", string.format("missing in %d of %d frames", noCrab, frames))
        drive.check(covers == 0, "nothing covers the previews")
        shot("1_preview")
        return true
    end, 20)
    add("the picture is taken", function(t) return t >= 1 end)
    local stills, dark, took, target = 0, 0, nil, nil
    add("let go", function(t)
        if t == 0 then
            local start, pictured = os.clock(), false
            target, held = player.position(), false
            onFrame = function()
                if ui.shown("still") then
                    stills = stills + 1
                    if stills == 2 and not pictured then pictured = true shot("2_still") end
                end
                if ui.shown("cover") then dark = dark + 1 end
                if not player.busy() then onFrame = nil took = os.clock() - start end
            end
            return
        end
        if onFrame then return end
        drive.check(stills > 0 and dark == 0, "a still hides the jump, not the dark cover", string.format("%d frames, %d dark", stills, dark))
        drive.check(took < 3, "it plays on", string.format("after %.1f s (with one picture taken)", took))
        drive.check(math.abs(player.position() - target) < 2, "from the place where the mouse was", string.format("%.1f s, %.1f s", target, player.position()))
        return true
    end, 15)
    add("afterwards", function(t)
        if t < 0.5 then return end
        drive.check(not ui.shown("still") and not ui.shown("cover"), "the still is gone")
        drive.log("%d bullets in the air", flying())
        shot("3_after")
        return true
    end)
    add("a click", function(t)
        if t < 1 then return end
        if t == 1 then held, part, target = true, 0.7, 0.7 * clip.length return end
        held = false
        if t < 2 or player.busy() then return end
        drive.check(math.abs(player.position() - target) < 2, "goes there", string.format("%.1f s, %.1f s", target, player.position()))
        return true
    end, 10)
    add("paused", function(t)
        if t == 0 then player.pause(true) held, part, target = true, 0.3, 0.3 * clip.length return end
        held = false
        if t < 2 or player.busy() then return end
        drive.check(math.abs(player.position() - target) < 1 and game.statics():IsGamePaused(game.controller()), "a click while paused: there, and still paused", string.format("%.1f s, %.1f s", target, player.position()))
        shot("4_real_paused")
        return true
    end, 10)
    add("the same as a still, to compare the colours", function(t)
        if t < 1 then return end
        local s, w, h = ui.screen("compare"), ui.size()
        for i, target_ in ipairs(camera.picture()) do ui.target(s, target_, 0, 0, w, h, i == 1 and 1 or 0.5) end
        ui.show(s, 105)
        return true
    end, 10)
    add("a picture of it", function(t)
        if t == 0.5 then shot("5_as_still") end
        if t >= 1.5 then ui.hide("compare") return true end
    end)
    add("leave while dragging", function(t) if t < 1 then return end held, part = true, 0.5 return t >= 1.5 end)
end
add("leave", function() player.close() return true end)
add("back in the lobby", function(t)
    held = false
    if t < 1 or opened or not drive.inLobby() then return end
    return drive.check(not ui.shown("still") and not ui.shown("cover") and not ui.shown("bar"), "nothing is left on the screen") or true
end, 30)
drive.run(steps)
