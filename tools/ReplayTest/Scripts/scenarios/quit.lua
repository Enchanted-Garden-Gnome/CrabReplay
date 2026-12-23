-- Quits a saved run in the middle of island 2: its stats must end there, with what was done until then.
local drive, list = require("drive"), require("list")
local kills, stayed
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "start a run", drive.newRun },
    { "island 1", function(t) drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.recording() and t >= 2 end, 40 },
    { "clear it", drive.clearIsland, 90 }, { "take a portal", drive.takePortal, 40 },
    { "island 2", function(t) drive.protect() return drive.gs().CurrentIsland == 2 and drive.recording() and t >= 2 end, 40 },
    { "clear it", drive.clearIsland, 90 },
    { "stay a little", function(t)
        drive.protect()
        kills, stayed = drive.pc().PlayerState.Eliminations, t
        return t >= 3
    end },
    { "to the lobby", drive.quitToLobby }, { "in the lobby", drive.inLobby, 40 },
    { "its stats", function(t)
        if t < 1 then return end -- (before the clean-up takes an unsaved run away)
        local files, stats, library = require("files"), require("stats"), require("library")
        local run = list.runs()[1]
        local kept = run and stats.parse(files.readStats(library.statsFile(run.id)))
        if not drive.check(kept and #kept.islands == 2, "two islands have stats") then return true end
        drive.check(kept.islands[2].length > 3, "island 2 has its length", string.format("%.1f s", kept.islands[2].length))
        drive.check(kept:counters(2).kills > 0 and kept:soFar(2, "kills") == kills, "and the game's kills", string.format("%d on it, %d so far, the game %d", kept:counters(2).kills, kept:soFar(2, "kills"), kills))
        local c = kept.islands[2].changes
        return drive.check(#c == 0 or c[#c].op ~= "-", "nothing was dropped in the end") or true
    end },
}
