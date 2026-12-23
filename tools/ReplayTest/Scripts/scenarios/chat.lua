-- Lists the chat messages of a run over two islands: recording must not write anything there.
local drive = require("drive")
local seen, count = {}, 0
local function chat()
    for _, row in ipairs(drive.all("CrabChatEntryRowUI")) do
        local id = row:GetFName():ToString()
        if row.ChatMessageText:IsValid() then
            local text = row.ChatMessageText:GetText():ToString()
            if text ~= "" and not seen[id .. text] then seen[id .. text] = true count = count + 1 drive.log("chat: [%s]", text) end
        end
    end
end
local function island() local g = drive.gs() return g and g.CurrentIsland or 0 end
local function on(n) return function(t) drive.protect() chat() return island() == n and drive.isStarted() and t >= 3 end end
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end }, { "start a run", drive.newRun },
    { "island 1", on(1), 40 }, { "clear 1", drive.clearIsland, 60 }, { "portal", drive.takePortal, 40 },
    { "island 2", on(2), 40 }, { "look", function(t) chat() return t >= 4 end },
    { "the first recording ended", function()
        if drive.options.NORECORD == "1" then return true end
        local clip = require("list").runs()[1].clips[1]
        return drive.check(clip.length and clip.length > 3, "island 1 was recorded", tostring(clip.length)) or true
    end },
    { "done", function() return drive.check(count == 0, "nothing in the chat", count .. " messages") or true end },
}
