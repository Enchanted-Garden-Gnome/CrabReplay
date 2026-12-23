-- The mod's buttons in the game's menus, without a window: they are there, say the right thing and look right.
-- The end screen is only imitated: its parts are shown on a screen of our own, so the game never ends a run.
local drive, ui, buttons = require("drive"), require("ui"), require("buttons")
local valid = drive.valid
local menu, pressed
local function create(class) local pc = drive.pc() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, class, pc) end
local function texts(container)
    local list = {}
    for i = 0, container:GetChildrenCount() - 1 do
        local b = container:GetChildAt(i)
        if b:GetFName():ToString():find("CrabReplayButton_", 1, true) and b:GetVisibility() ~= 1 then
            list[#list + 1] = b:GetChildAt(0):GetText():ToString() .. (b:GetIsEnabled() and "" or " (off)")
        end
    end
    return table.concat(list, ", ")
end
local function pause(name, want)
    return { "pause menu " .. name, function(t)
        drive.protect()
        if t == 0 then menu = create(drive.pc().InGameMenuToSpawn) menu:AddToViewport(50) drive.pc().InGameMenuUI = menu end
        if t == 1 then drive.shot(name) end
        if t < 2 then return end
        local box = menu.ResumeButton:GetParent()
        drive.check(texts(box) == want, name .. ": " .. want, texts(box))
        drive.check(box:GetChildAt(0):GetAddress() == menu.ResumeButton:GetAddress(), "the game's own buttons are where they were")
        menu:RemoveFromParent()
        return true
    end }
end
local over
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 2 end },
    pause("lobby", "REPLAYS"),
    { "the end screen", function(t)
        if t == 0 then -- (its parts on a screen of our own)
            over = create(drive.pc().GameOverUIToSpawn)
            local screen = ui.screen("imitation")
            screen.tree.RootWidget = over.WidgetTree.RootWidget
            ui.show(screen, 60)
            pressed = 0
            buttons.over{ { text = "SAVE REPLAY", act = function() pressed = pressed + 1 end }, { text = "RUN STATS", act = function() end } }
        end
        if t == 1 then drive.shot("over") end
        if t < 2 then return end
        local r = drive.textAt("SAVE REPLAY")
        ui.mouse = function() return r.x + 10, r.y + 10 end
        buttons.click()
        drive.check(pressed == 1, "a click on Save Replay presses it")
        buttons.over{ { text = "REPLAY SAVED", off = true, act = function() pressed = pressed + 1 end } }
        buttons.click()
        drive.check(pressed == 1 and drive.textAt("REPLAY SAVED") ~= nil and not drive.textAt("SAVE REPLAY"), "then it says so and cannot be pressed")
        buttons.over(nil)
        drive.check(not ui.shown("over"), "and goes away")
        ui.hide("imitation")
        return true
    end },
    { "start a run", drive.newRun },
    { "island 1", function(t) drive.protect() return drive.gs() and drive.gs().CurrentIsland == 1 and drive.recording() and t >= 3 end, 40 },
    pause("run", "SAVE REPLAY, RUN STATS"),
}
