-- The crab stands still and unharmed while the enemies attack, on island 1, FROM (default 23) and FROM + 1; then the
-- replays are watched. Do the enemies' bullets show there as well? Lines: "bullet TIME PLACE KIND OWNER".
local drive, list = require("drive"), require("list")
local FROM, SECONDS = tonumber(drive.options.FROM) or 23, tonumber(drive.options.SECONDS) or 12
local notes, visible, on = {}, {}, false
local clock

local function look()
    for _, p in ipairs(drive.all("CrabProjectile")) do
        local id, shown = p:GetAddress(), not p.bHidden
        if shown and not visible[id] then
            pcall(function()
                local i, l = p.ProjectileInfo, p:K2_GetActorLocation()
                local owner = drive.valid(i.OwningC) and i.OwningC:GetClass():GetFName():ToString() or "none"
                notes[#notes + 1] = string.format("bullet %.2f %.0f,%.0f,%.0f %s %s", clock(), l.X, l.Y, l.Z, i.ProjectileDA:GetFName():ToString(), owner)
            end)
        end
        visible[id] = shown
    end
end
RegisterHook("/Script/CrabChampions.CrabEnemyC:OnRep_CurrentActionIndex", function(self)
    if on then pcall(function() local e = self:get() notes[#notes + 1] = string.format("action %.2f %s %d", clock(), e:GetClass():GetFName():ToString(), e.CurrentActionIndex) end) end
end)
LoopInGameThreadWithDelay(1, function() if on then pcall(look) end end)
local function write(name)
    local f = assert(io.open(drive.options.OUT .. "/" .. name .. ".txt", "w"))
    f:write(table.concat(notes, "\n"), "\n") f:close()
    drive.log("%s: %d notes", name, #notes)
    notes, visible = {}, {}
end

if drive.start == 1 then
    local began, here = 0, 0
    clock = function() return drive.time() - began end
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPostPortal", function() began, here, on = drive.time(), drive.gs().CurrentIsland, true end)
    RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPrePortal", function()
        if on then on = false write(string.format("%02d_rec", here)) end
    end)
    local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun } }
    for n, i in ipairs{ 1, FROM, FROM + 1 } do
        steps[#steps + 1] = { "island " .. i, function() drive.protect() return here == i end, 40 }
        steps[#steps + 1] = { "be attacked", function(t) drive.protect() return t >= SECONDS end, SECONDS + 5 }
        steps[#steps + 1] = { "clear it", drive.clearIsland, 45 }
        steps[#steps + 1] = { "take a portal", function(t)
            if not drive.takePortal(t) then return end
            if n == 1 then drive.gs().CurrentIsland = FROM - 1 end
            return true
        end, 40 }
    end
    steps[#steps + 1] = { "the last one is closed", function(t) drive.protect() if here ~= FROM + 2 or t < 2 then return end drive.nextStart() return "stop" end, 40 }
    return drive.run(steps)
end

local player = require("player")
local clips, at, ended = nil, nil, false
clock = function() return player.position() end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open the run", function()
        clips = list.runs()[1].clips
        for _, c in ipairs(clips) do drive.log("%d %s %s %.0fs", c.island, c.type, c.map, c.length) end
        drive.check(#clips == 3, "three recordings")
        player.open(clips, 1, { onClip = function(i) at, notes, visible, on = i, {}, {}, true end, onEnd = function() ended = true end })
        return true
    end },
    { "watch all of it", function() return ended end, 150 },
}
local busy = false
LoopInGameThreadWithDelay(20, function()
    local now = player.busy()
    if now and not busy and at and #notes > 0 then on = false write(string.format("%02d_play", clips[at].island)) end
    busy = now
end)
