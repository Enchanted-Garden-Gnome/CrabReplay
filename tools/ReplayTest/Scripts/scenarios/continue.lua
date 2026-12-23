-- Leaves a run on island 5 to the lobby, then continues it: the recording must go on in the same run.
local drive, list = require("drive"), require("list")
local islands = 5
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end
local function portal(name)
    for _, p in ipairs(drive.all("CrabPortal")) do
        if p:HasAuthority() and p:GetFName():ToString():find(name, 1, true) then return p end
    end
end
local steps = { { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun } }
for i = 1, islands do
    steps[#steps + 1] = { "island " .. i, function(t) drive.protect() return island() == i and drive.recording() and t >= 2 end, 40 }
    if i < islands then
        steps[#steps + 1] = { "clear it", drive.clearIsland, 90 }
        steps[#steps + 1] = { "take a portal", drive.takePortal, 40 }
    end
end
local before, leftOn
for _, s in ipairs{
    { "to the lobby", drive.quitToLobby },
    { "in the lobby", drive.inLobby, 40 },
    { "wait for the clean-up", function(t) return t >= 7 end },
    { "the run is kept, as the game offers to continue it", function()
        before = list.runs()[1]
        drive.check(portal("ContinueRun") ~= nil, "there is a Continue Run portal")
        return drive.check(before and before.state == "unfinished" and #before.clips == islands, "the run is kept",
            before and before.state .. ", " .. #before.clips .. " islands" or "no run") or true
    end },
    { "continue", function() drive.pawn():ServerInteract(portal("ContinueRun")) return true end },
    { "it goes on", function(t) drive.protect() return island() > 1 and drive.recording() and t >= 3 end, 40 },
    { "the same run", function()
        local runs = list.runs()
        local run, now = runs[1], island()
        drive.check(#runs == 1 and run.id == before.id and run.state == "playing", "one run, the same one", #runs .. " runs")
        for i, c in ipairs(run.clips) do drive.check(c.island == i, "island " .. i .. " is there once") end
        local files, stats, library = require("files"), require("stats"), require("library")
        local kept = stats.parse(files.readStats(library.statsFile(run.id)))
        drive.check(kept and #kept.islands == islands, "the stats of all islands before leaving", kept and #kept.islands .. " islands")
        leftOn = now
        return drive.check(#run.clips == now, "up to the island continued on", string.format("%d recordings, on island %d", #run.clips, now)) or true
    end },
    { "clear it", drive.clearIsland, 90 }, { "take a portal", drive.takePortal, 40 },
    { "the next island", function(t) drive.protect() return island() == leftOn + 1 and drive.recording() and t >= 2 end, 40 },
    { "its stats replaced the old ones", function()
        local files, stats, library = require("files"), require("stats"), require("library")
        local kept = stats.parse(files.readStats(library.statsFile(before.id)))
        if not drive.check(kept ~= nil, "the stats can be read") then return true end
        for i, is in ipairs(kept.islands) do drive.check(is.island == i and is.length > 0, "stats of island " .. i .. " are there once", string.format("%d, %.1f s, %d kills", is.island, is.length, kept:counters(i).kills)) end
        return drive.check(#kept.islands == leftOn, "up to the island played again", #kept.islands .. ", " .. leftOn) or true
    end },
} do steps[#steps + 1] = s end
drive.run(steps)
