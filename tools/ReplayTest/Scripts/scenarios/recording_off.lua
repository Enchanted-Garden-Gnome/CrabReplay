-- Start 1 records a run up to island 5 and turns recording off in the file. Start 2 continues that run and starts
-- another one: nothing may be recorded, and the replay that is there must stay as it is while it is saved.
local drive, list, files = require("drive"), require("list"), require("files")
local islands = 5
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end
local LIST = files.folder .. "crabreplay_runs.txt"
local function change(path, from, to)
    local text, n = files.read(path):gsub(from, to)
    drive.check(n == 1 and files.write(path, text), "changed " .. path:match("[^/]+$"), n)
end
local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end } }
local function add(...) for _, s in ipairs{ ... } do steps[#steps + 1] = s end end

if drive.start == 1 then
    add{ "start a run", drive.newRun }
    for i = 1, islands do
        add{ "island " .. i, function(t) drive.protect() return island() == i and drive.recording() and t >= 2 end, 40 }
        if i < islands then add({ "clear it", drive.clearIsland, 90 }, { "take a portal", drive.takePortal, 40 }) end
    end
    add({ "to the lobby", drive.quitToLobby }, { "in the lobby", drive.inLobby, 40 }, { "wait for the clean-up", function(t) return t >= 7 end },
        { "next start", function()
            change(LIST, "|unfinished|0|", "|unfinished|1|") -- (saved)
            change(package.path:match(";([^;]*CrabReplay/Scripts)/") .. "/settings.txt", "record = 1", "record = 0")
            if drive.finishedBadly() then return "stop" end
            drive.nextStart()
            return "stop"
        end })
    return drive.run(steps)
end

local before
local function same(when)
    local now = files.read(LIST)
    drive.check(now == before, "the list is as it was " .. when)
    for _, c in ipairs(list.runs()[1].clips) do drive.check(list.fileSize(c.file) == c.size, "island " .. c.island .. " is still there") end
end
local function portal()
    for _, p in ipairs(drive.all("CrabPortal")) do
        if p:HasAuthority() and p:GetFName():ToString():find("ContinueRun", 1, true) then return p end
    end
end
add({ "continue", function()
        before = files.read(LIST)
        drive.check(#list.runs() == 1 and #list.runs()[1].clips == islands, "the saved run is there")
        drive.pawn():ServerInteract(portal())
        return true
    end },
    { "it goes on, not recorded", function(t)
        drive.protect()
        if island() <= 1 or t < 5 then return end
        drive.check(not drive.recording(), "no recording")
        same("while continuing it")
        return true
    end, 40 },
    { "to the lobby", drive.quitToLobby }, { "in the lobby", drive.inLobby, 40 }, { "wait for the clean-up", function(t) return t >= 7 end },
    { "still the same", function() same("after leaving it") return true end },
    { "start a run", drive.newRun },
    { "a new run is not recorded", function(t)
        drive.protect()
        if island() ~= 1 or t < 5 then return end
        local runs = list.runs()
        drive.check(not drive.recording() and #runs == 1 and runs[1].saved and #runs[1].clips == islands, "no recording, and the saved run stays")
        return true
    end, 40 })
drive.run(steps)
