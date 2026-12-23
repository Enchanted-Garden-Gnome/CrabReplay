-- Recording must not change how many players the game counts: it scales enemies and more by that number.
local drive = require("drive")
local function players()
    local t = {}
    local a = drive.gs().PlayerArray
    for i = 1, #a do
        local p = a[i]
        t[i] = string.format("%s %s spectator %s only %s owner %s", p:GetClass():GetFName():ToString(), p:GetFName():ToString(),
            tostring(p.bIsSpectator), tostring(p.bOnlySpectator), drive.valid(p:GetOwner()) and p:GetOwner():GetFName():ToString() or "-")
    end
    return #a, table.concat(t, " | ")
end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 },
    { "let it settle", function(t) return t >= 3 end },
    { "count in the lobby", function() drive.log("%d: %s", players()) return true end },
    { "start a run", drive.newRun },
    { "arrive", function() return drive.gs().CurrentIsland == 1 and drive.recording() end, 40 },
    { "count while recording", function(t)
        drive.protect()
        local n, text = players()
        drive.log("%d: %s", n, text)
        if t < 2 then return end
        drive.check(drive.recording(), "still recording")
        return drive.check(n == 1, "one player counted while recording", tostring(n)) or true
    end },
}
