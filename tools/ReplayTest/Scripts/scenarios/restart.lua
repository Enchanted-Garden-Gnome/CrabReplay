-- The game's Quick Restart (pause menu), on island 2 and on island 1: each time a new run must be recorded.
-- Needs a window.
local drive, list = require("drive"), require("list")
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end
local last
LoopInGameThreadWithDelay(20, function() pcall(function()
    local g = drive.gs()
    local s = g and string.format("type %s, match %s, island %d", tostring(g.CurrentIslandType), tostring(g.MatchState), g.CurrentIsland) or "no game"
    if s ~= last then last = s drive.log("  state: %s", s) end
end) end)

local function restart(t)
    drive.protect()
    if t == 0 then drive.input("REALKEY ESC") return end
    for _, m in ipairs(drive.all("CrabInGameMenuUI")) do
        if m:IsInViewport() or t > 4 then drive.log("restart through %s", m:GetFName():ToString()) m:OnPressedQuickRestartButton() return true end
    end
end
local ids = {}
local function newRunOn1(what)
    return { what, function(t)
        drive.protect()
        local runs = list.runs()
        local run = runs[#runs]
        local good = island() == 1 and drive.recording() and run and run.id ~= ids[#ids] and #run.clips == 1
        if not good and t < 20 then return end
        ids[#ids + 1] = run and run.id
        return drive.check(good, what, string.format("%d runs, island %d, recording %s, %d recordings", #runs, island(), tostring(drive.recording()), run and #run.clips or 0)) or true
    end }
end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun },
    newRunOn1("the first run is recorded"),
    { "clear it", drive.clearIsland, 90 }, { "take a portal", drive.takePortal, 40 },
    { "island 2", function(t) drive.protect() return island() == 2 and drive.recording() and t >= 2 end, 40 },
    { "restart on island 2", restart, 15 },
    { "a moment", function(t) return t >= 2 end },
    newRunOn1("a restart on island 2 is a new run"),
    { "a moment more", function(t) drive.protect() return t >= 4 end },
    { "restart on island 1", restart, 15 },
    { "and a moment", function(t) return t >= 2 end },
    newRunOn1("a restart on island 1 is a new run"),
}
