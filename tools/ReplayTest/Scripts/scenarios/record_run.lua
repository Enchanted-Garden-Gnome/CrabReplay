-- Plays islands 1 to LAST (default 3) and quits: one recording per island, started on arrival, and nothing left
-- in the lobby because the run was not saved and cannot be continued.
local drive, list = require("drive"), require("list")
local LAST = tonumber(drive.options.LAST) or 3

local arrivedAt, startedAt, firstShotAt = {}, {}, {}
local maps, files, already = {}, {}, {}
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end

RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPostPortal", function()
    arrivedAt[island()] = drive.time()
    already[island()] = drive.recording()
    drive.log("crab appears on island %d at %.2f, match state %s", island(), drive.time(), tostring(drive.gs().MatchState))
end)
RegisterHook("/Script/CrabChampions.CrabPlayerC:ClientPrePortal", function() drive.log("portal at %.2f, island %d", drive.time(), island()) end)
RegisterHook("/Script/CrabChampions.CrabLM:MulticastSpawnCosmeticProjectile", function()
    local i = island()
    if not firstShotAt[i] then firstShotAt[i] = drive.time() end
end)
local was = false
LoopInGameThreadWithDelay(1, function()
    pcall(function()
        local now = drive.recording()
        if now and not was and island() > 0 then startedAt[island()] = startedAt[island()] or drive.time() end
        if now ~= was then drive.log("recording %s at %.2f, island %d", now and "on" or "off", drive.time(), island()) end
        was = now
    end)
end)

-- The engine's limit on events sent at once, which the recorder raises.
local function eventLimit()
    return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):GetConsoleVariableIntValue("net.MaxRPCPerNetUpdate")
end
local usualLimit

local function visibleMaps()
    local t = {}
    for _, l in ipairs(drive.all("LevelStreaming")) do
        if l:IsLevelVisible() then t[#t + 1] = l:GetWorldAssetPackageFName():ToString():match("[^/]+$") end
    end
    return table.concat(t, "+")
end

local steps = {
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 3 end },
    { "the usual event limit", function()
        usualLimit = eventLimit()
        return drive.check(usualLimit > 0 and usualLimit < 10000, "the event limit is the game's own before a run", tostring(usualLimit)) or true
    end },
    { "start a run", drive.newRun },
}
for i = 1, LAST do
    steps[#steps + 1] = { "arrive on island " .. i, function() drive.protect() return island() == i and arrivedAt[i] ~= nil end, 40 }
    steps[#steps + 1] = { "stay a moment on island " .. i, function(t) drive.protect() maps[i] = visibleMaps() return t >= 4 end }
    if i < LAST then
        steps[#steps + 1] = { "clear island " .. i, drive.clearIsland, 90 }
        steps[#steps + 1] = { "take a portal", drive.takePortal, 40 }
    end
end
steps[#steps + 1] = { "check the list", function()
    local runs = list.runs()
    drive.check(#runs == 1, "one run in the list", #runs .. " runs")
    local clips = runs[1] and runs[1].clips or {}
    drive.check(#clips == LAST, "one recording per island", #clips .. " recordings")
    for i, c in ipairs(clips) do
        files[i] = c.file
        -- (the last one is still being recorded: the list gets its map when it stops)
        drive.check(c.island == i and maps[i] and (c.length == nil or ("+" .. maps[i] .. "+"):find("+" .. c.map .. "+", 1, true) ~= nil),
            "recording " .. i .. " has its island and map", string.format("%s, %s; on screen %s", c.island, c.map, tostring(maps[i])))
        if i < LAST then drive.check((c.length or 0) > 3 and (list.fileSize(c.file) or 0) > 20000, "recording " .. i .. " is finished", string.format("%.1f s, %d bytes", c.length or -1, list.fileSize(c.file) or -1)) end
    end
    for i = 1, LAST do
        local a, s, f = arrivedAt[i] or -1, startedAt[i] or 1e9, firstShotAt[i] or 1e9
        drive.check(already[i], "island " .. i .. " is recorded when the crab appears", string.format("%.3f s after", s - a))
        drive.check(s < f, "island " .. i .. ": before the first shot", string.format("first shot %.2f s after", f - s))
    end
    return true
end }
steps[#steps + 1] = { "the raised limit", function() return drive.check(eventLimit() == 10000, "it is raised while recording", tostring(eventLimit())) or true end }
steps[#steps + 1] = { "quit to the lobby", drive.quitToLobby }
steps[#steps + 1] = { "wait for the lobby again", drive.inLobby, 60 }
steps[#steps + 1] = { "let the mod decide", function(t) return t >= 8 end }
steps[#steps + 1] = { "check that nothing is left", function()
    drive.check(eventLimit() == usualLimit, "the event limit is back", tostring(eventLimit()))
    drive.check(#list.runs() == 0, "the unsaved run is off the list", #list.runs() .. " runs")
    local left = 0
    for _, f in ipairs(files) do if list.fileSize(f) then left = left + 1 end end
    drive.check(left == 0 and #files == LAST, "its recordings are deleted", left .. " of " .. #files .. " left")
    return true
end }
drive.run(steps)
