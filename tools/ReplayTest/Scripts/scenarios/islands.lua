-- A real run over islands 1 to LAST (default 7: with the shop and the elite island), a different weapon on each
-- (WEAPONS=a,b,...), SECONDS (default 8) of fighting on each; then every island's replay is compared.
-- FROM=n: after island 1 the run goes on at island n (keep it below 29: that counts as a win).
-- Needs a window: the mouse does the shooting.
local drive, list, shots = require("drive"), require("list"), require("shots")
local LAST, SECONDS = tonumber(drive.options.LAST) or 7, tonumber(drive.options.SECONDS) or 8
local FROM = tonumber(drive.options.FROM) or 2
local WEAPONS = {}
for w in (drive.options.WEAPONS or "AutoRifle,Minigun,Flamethrower,RocketLauncher,LightningScepter,IceStaff,LaserCannons"):gmatch("[^,]+") do WEAPONS[#WEAPONS + 1] = w end
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end

if drive.start == 1 then
    local began, here = 0, 0
    shots.watch(function() return drive.time() - began end)
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPostPortal", function()
        began, here = drive.time(), island()
        shots.arrive()
    end)
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPrePortal", function()
        if shots.on then
            shots.on = false
            shots.write(string.format("%02d_recorded", here))
            shots.clear()
        end
    end)
    local steps = {
        { "wait for the lobby", drive.inLobby, 90 },
        { "let it settle", function(t) return t >= 3 end },
        { "hold the fire button", function() drive.log("FIRE %d", 300) return true end },
        { "first weapon", function() return drive.equip(WEAPONS[1]) end },
        { "start a run", drive.newRun },
    }
    for n = 1, LAST do
        local i = n == 1 and 1 or FROM + n - 2
        steps[#steps + 1] = { "island " .. i .. " with " .. WEAPONS[(n - 1) % #WEAPONS + 1], function() drive.protect() return here == i end, 40 }
        steps[#steps + 1] = { "fight", function(t)
            drive.protect() drive.aimAtNearest()
            if t == 0 then drive.log("type %d, map state %s", drive.gs().CurrentIslandType, tostring(drive.gs().MatchState)) end
            if t == 1 and n > 1 then drive.equip(WEAPONS[(n - 1) % #WEAPONS + 1]) end
            if t % 3 == 2 then drive.pawn():ServerMelee() end
            if t % 4 == 3 then drive.pawn():ServerDash(1) end
            return t >= SECONDS
        end, SECONDS + 5 }
        steps[#steps + 1] = { "clear it", drive.clearIsland, 45 }
        steps[#steps + 1] = { "take a portal", function(t)
            if not drive.takePortal(t) then return end
            if n == 1 then drive.gs().CurrentIsland = FROM - 1 end
            return true
        end, 40 }
    end
    steps[#steps + 1] = { "one more island", function() drive.protect() return island() == FROM + LAST - 1 and drive.recording() end, 40 }
    steps[#steps + 1] = { "give the files time", function(t) drive.protect() if t < 2 then return end drive.nextStart() return "stop" end }
    return drive.run(steps)
end

local player = require("player")
local clips, at, ended = nil, nil, false
shots.watch(function() return player.position() end)
local function finishClip()
    if at then shots.write(string.format("%02d_played", clips[at].island)) end
    shots.clear()
end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 3 end },
    { "open the run", function()
        clips = list.runs()[1].clips
        local text = {}
        for i, c in ipairs(clips) do text[i] = string.format("%d %s %s %.0fs %.1fMB", c.island, c.type, c.map, c.length, c.size / 1e6) end
        drive.log("%s", table.concat(text, " | "))
        drive.check(#clips == LAST, "one recording per island", #clips .. " of " .. LAST)
        for _, c in ipairs(clips) do c.length = c.length + 0.5 end -- (to the very end)
        shots.on = true
        player.open(clips, 1, { onClip = function(i) at = i shots.clear() player.speed(2) end, onEnd = function() ended = true end })
        return true
    end },
    { "watch all of it", function()
        -- each clip's notes are written when the next one appears
        return ended
    end, 300 },
}
-- a clip is over when the player leaves it: write the notes before the next one's come in
local busy = false
LoopInGameThreadWithDelay(20, function()
    local now = player.busy()
    if now and not busy and at then pcall(finishClip) at = nil end
    if not now then at = at or player.index() end
    busy = now
end)
