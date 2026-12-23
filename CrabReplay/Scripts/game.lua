-- Everything that reads the game's state or talks to it.
local game = {}

function game.statics() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end
function game.kismet() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end

-- (nil and false are simply not valid)
function game.valid(o) return o and o:IsValid() or false end
local valid = game.valid

-- The game's live objects of a class.
function game.all(class)
    local list = {}
    for _, o in ipairs(FindAllOf(class) or {}) do
        if valid(o) and not o:GetFullName():find("Default__", 1, true) then list[#list + 1] = o end
    end
    return list
end

-- The world on screen, asked from the engine each time. Its objects must not be kept: after a change of map the
-- engine reuses their memory, IsValid() still says true, and reading them gives nonsense.
local engine
local function world()
    if not engine then engine = game.all("GameEngine")[1] end -- (lives as long as the game)
    local viewport = engine and engine.GameViewport
    local w = valid(viewport) and viewport.World
    return valid(w) and w or nil
end

local function gameState()
    local w = world()
    local gs = w and w.GameState
    return valid(gs) and gs:IsA("/Script/CrabChampions.CrabGS") and not gs:IsActorBeingDestroyed() and gs or nil
end

-- The game state of the running game (not of a replay), or nil.
local function liveState()
    local gs = gameState()
    return gs and gs:HasAuthority() and gs or nil
end

-- The game state shown by a replay, or nil.
function game.replayState()
    local gs = gameState()
    return gs and not gs:HasAuthority() and gs or nil
end

function game.inReplay() return game.replayState() ~= nil end

-- The player's crab in a replay, or nil.
function game.replayCrab()
    local gs = game.replayState()
    if not gs then return nil end
    for i = 1, #gs.PlayerArray do
        local state = gs.PlayerArray[i]
        local pawn = valid(state) and state.PawnPrivate
        if valid(pawn) and pawn:IsA("/Script/CrabChampions.CrabPlayerC") and not pawn:IsActorBeingDestroyed() then return pawn end
    end
end

-- The local player's controller: the game's own in a run, a plain one in a replay.
function game.controller()
    local w = world()
    local instance = w and w.OwningGameInstance
    local player = valid(instance) and #instance.LocalPlayers > 0 and instance.LocalPlayers[1]
    local pc = valid(player) and player.PlayerController
    return valid(pc) and not pc:IsActorBeingDestroyed() and pc or nil
end

function game.console(command)
    local pc = game.controller()
    if not pc then return end
    game.kismet():ExecuteConsoleCommand(pc, command, pc)
end

-- A key as Unreal wants it.
local keys = {}
function game.key(name)
    keys[name] = keys[name] or { KeyName = FName(name) }
    return keys[name]
end

-- Is the key down, or was it pressed and let go since the last frame?
function game.keyDown(pc, name) return pc:IsInputKeyDown(game.key(name)) or pc:WasInputKeyJustPressed(game.key(name)) end

-- The world's clock in seconds, or nil while there is no game.
function game.worldTime()
    local gs = liveState() or game.replayState()
    return gs and gs:GetServerWorldTimeSeconds()
end

-- Shows a short text with the game's own pop-up.
function game.notify(text)
    local pc = game.controller()
    if pc and not game.inReplay() then pc:ClientInventoryEvent(text) end
end

-- Is a menu open: the game's, or a window of another mod with a mouse cursor?
function game.menuOpen()
    local pc = game.controller()
    return pc == nil or not liveState() or valid(pc.ActiveFocusMenuUI) or pc.bShowMouseCursor == true
end

-- Lets the player's crab react to the keys, or not.
function game.crabInput(on)
    local pc = game.controller()
    if pc and liveState() then pc:ClientSetIsCharacterInputEnabled(on) end
end

-- Gives the mouse to a screen and stops the crab, or (without a screen) the other way around.
function game.mouseTo(widget)
    local pc = game.controller()
    if not pc or not liveState() then return end
    local library = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    pc:ClientSetIsCharacterInputEnabled(widget == nil)
    if widget then library:SetInputMode_UIOnlyEx(pc, widget, 0) else library:SetInputMode_GameOnly(pc) end
    pc.bShowMouseCursor = widget ~= nil
end

-- With a screen up (see mouseTo) Unreal hears no keys. This lets it hear them, without the game doing anything with
-- them: Enter would open the chat. Undone by game.ignoreKeys(false), after the screen is gone.
function game.hearKeys()
    local pc = game.controller()
    if not pc or not liveState() then return end
    game.ignoreKeys(true)
    StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_GameAndUIEx(pc, nil, 0, false)
end
function game.ignoreKeys(on)
    local pc = game.controller()
    if not pc or not liveState() then return end
    if on then pc:DisableInput(pc) else pc:EnableInput(pc) end
end

-- Gives the keys and the mouse back to a menu of the game. It only hears the keys while one of its buttons is
-- selected, and Esc is a key of the game itself, so the game has to listen, too.
function game.refocus(menu)
    local pc = game.controller()
    local first = #menu.FocusableWidgetArray > 0 and menu.FocusableWidgetArray[1]
    StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_GameAndUIEx(pc, valid(first) and first or menu, 0, false)
end

-- Gives the keys and the mouse to a screen, and changes nothing else.
function game.focus(widget)
    local pc = game.controller()
    if pc and valid(widget) then StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_UIOnlyEx(pc, widget, 0) end
end

-- The game's version number, as text.
function game.build()
    local gi = game.all("CrabGI")[1]
    return gi and tostring(gi.CrabChampionsVersion) or ""
end

-- The player's counters, health and inventory in a run, or nil.
function game.playerState()
    local pc = game.controller()
    local ps = pc and liveState() and pc.PlayerState
    return valid(ps) and ps:IsA("/Script/CrabChampions.CrabPS") and ps or nil
end

-- Names of the game's enum values, read from the game: an update can add values.
local names = {}
local function enumName(enum, value)
    if not names[enum] then
        local list = {}
        StaticFindObject("/Script/CrabChampions." .. enum):ForEachName(function(name, v)
            list[v] = name:ToString():gsub("^.*::", "")
        end)
        names[enum] = list
    end
    return names[enum][value] or "None"
end
game.enumName = enumName

-- Short names of the levels on screen besides the lobby and the always-loaded one.
function game.maps()
    local list = {}
    for _, level in ipairs(game.all("LevelStreaming")) do
        if level:IsLevelVisible() then
            local name = level:GetWorldAssetPackageFName():ToString():match("[^/]+$")
            if name ~= "Lobby" then list[#list + 1] = name end
        end
    end
    return list
end

-- Is the game offering to continue a run (in the lobby)?
function game.canContinue()
    for _, portal in ipairs(game.all("CrabPortal")) do
        if portal:HasAuthority() and enumName("ECrabIslandType", portal.IslandType) == "ContinueRun" then return true end
    end
    return false
end

-- The game's list of players, as { state, ... }.
function game.players()
    local list, gs = {}, liveState()
    if gs then for i = 1, #gs.PlayerArray do list[i] = gs.PlayerArray[i] end end
    return list
end

-- Makes these the only players the game counts.
function game.setPlayers(list)
    local gs = liveState()
    if not gs then return end
    gs.PlayerArray:Empty()
    for i, player in ipairs(list) do
        local _ = gs.PlayerArray[i] -- (reading past the end adds an entry)
        gs.PlayerArray[i] = player
    end
end

-- What the watcher needs (see watcher.lua), or nil while nothing is loaded. lookForMap: search for the island's
-- map, which is slow and only needed on arrival; otherwise the map found last is given again.
local map
function game.state(lookForMap)
    local gs = liveState()
    if not gs then
        if game.replayState() then return { replay = true } end
        return nil
    end
    if lookForMap then map = gs.CurrentIsland > 0 and game.maps()[1] or nil end
    return {
        islandType = enumName("ECrabIslandType", gs.CurrentIslandType),
        matchState = enumName("ECrabMatchState", gs.MatchState),
        island = gs.CurrentIsland,
        difficulty = enumName("ECrabRank", gs.Difficulty),
        players = gs.PlayerArray:GetArrayNum(),
        map = map,
    }
end

return game
