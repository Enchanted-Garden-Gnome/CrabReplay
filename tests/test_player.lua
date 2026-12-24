-- Jumps and previews: the level manager from before a jump must never be used after it, an empty bullet pool must
-- not be searched for again and again, and letting go of the timeline waits for the preview.
local loaded = { "game", "log", "files", "recorder", "player", "scout", "puppets" }
local before = {}
for _, name in ipairs(loaded) do before[name] = package.loaded[name] end
local realClock = os.clock
local time, world, console, searches, step, shot = 100, 0, {}, 0, nil, nil
os.clock = function() return time end
local frame
LoopInGameThreadWithDelay = function(ms, fn) if ms == 1 then frame = fn else step = fn end end
RegisterHook = function(_, fn) shot = fn end
FName = FName or function(s) return s end

local function manager(address, bullets)
    local m = { address = address, dead = false, PooledProjectiles = {} }
    for i = 1, bullets do m.PooledProjectiles[i] = {} end
    return setmetatable({}, { __index = function(_, key)
        assert(not m.dead, "the deleted level manager was used: " .. key)
        if key == "GetAddress" then return function() return m.address end end
        if key == "IsActorBeingDestroyed" then return function() return false end end
        return m[key]
    end }), m
end
local current, inner = manager(1, 3)
local crab, bullets = { address = 11 }, {}
local pc = { }
local function bullet() return { bHidden = true, IsActorBeingDestroyed = function() return false end } end
local statics = {
    GetTimeSeconds = function() return world end, GetRealTimeSeconds = function() return 0 end,
    IsGamePaused = function() return false end, LoadStreamLevel = function() end,
    GetStreamingLevel = function() return { IsLevelVisible = function() return true end } end,
}
package.loaded.game = {
    controller = function() return pc end, statics = function() return statics end, valid = function(o) return o ~= nil end,
    console = function(c) console[#console + 1] = c end, inReplay = function() return true end,
    state = function() return { replay = true } end,
    replayCrab = function() return crab and { GetAddress = function() return crab.address end } end,
    all = function(class)
        if class == "CrabLM" then return { current } end
        searches = searches + 1
        return bullets
    end,
}
package.loaded.log = { guarded = function(_, fn) return fn end, info = function() end }
local disk = {}
package.loaded.files = { io = function() return { size = function() return 1 end } end,
    readMoves = function(name) return disk[name] end, writeMoves = function(name, text) disk[name] = text return true end }
package.loaded.recorder, package.loaded.player = { addDriver = function() end }, nil
local standing, shownX, notes = false, nil, 0
package.loaded.puppets = { start = function() standing = true end, stop = function() standing = false end, forget = function() standing = false end,
    show = function(note) assert(standing) shownX = note.crab.x end }
package.loaded.scout = { forget = function() end, note = function() -- (the crab walks 100 a second)
    notes = notes + 1
    return { crab = { x = (package.loaded.player.position() + 0.05) * 100, y = 0, z = 0, yaw = 0 }, enemies = {}, bullets = {} }
end }

local function scrubs()
    local list = {}
    for _, c in ipairs(console) do list[#list + 1] = c:match("^demoscrub (.+)$") end
    return table.concat(list, " ")
end
local function run(seconds) for _ = 1, math.ceil(seconds / 0.05) do time, world = time + 0.05, world + 0.4 step() end end
-- what the engine does for a jump: another level manager with an empty pool, and another crab
local function engineJumps(address)
    inner.dead = true
    current, inner = manager(address, 0)
    crab = { address = address + 10 }
end

local ok, err = pcall(function()
    local player = require("player")
    bullets = { bullet(), bullet() }
    player.open({ { file = "a.replay", map = "m", length = 60, island = 1 } }, 1, { onClip = function() end, onEnd = function() end })
    step() step()
    assert(player.opening(), "opening until its first picture is there")
    engineJumps(2)
    run(1)
    assert(not player.busy() and not player.opening(), "it plays")

    -- a jump while a fight has just emptied the pool
    inner.PooledProjectiles = {}
    console = {}
    player.jump(30)
    step()
    assert(player.busy(), "still jumping")
    engineJumps(3)
    run(0.2)
    run(2)
    assert(not player.busy(), "landed")
    inner.dead = true -- (also what the engine does later must not matter)
    run(0.5)
    current, inner = manager(4, 0)

    -- all bullets in use: many shots at once must not search for each of them
    bullets, searches = {}, 0
    for _ = 1, 500 do shot({ get = function() return current end }) end
    assert(searches <= 1, searches .. " searches for 500 shots in one moment")
    time = time + 0.1
    shot({ get = function() return current end })
    assert(searches == 2, "a moment later it looks again")
    bullets = { bullet() }
    current, inner = manager(5, 0)
    shot({ get = function() return current end })
    assert(#inner.PooledProjectiles == 1, "a new level manager gets its bullets at once")

    -- dragging
    console = {}
    player.preview(20.7)
    player.preview(25.2)
    player.preview(40.9)
    assert(scrubs() == "20", "one at a time: " .. scrubs())
    assert(player.busy() and player.position() == 40.9, "the time follows the mouse")
    assert(not player.previewed(), "nothing to see yet")
    crab = nil
    player.preview(40.9)
    engineJumps(6)
    player.preview(40.9)
    assert(scrubs() == "20 40", "then the newest: " .. scrubs())
    player.jump(5)
    assert(scrubs() == "20 40", "no jump in between")
    assert(not player.previewed(), "that one is on its way")
    engineJumps(7)
    step()
    assert(player.previewed(), "there")
    player.preview(40.95)
    assert(scrubs() == "20 40", "the same second is not asked for twice")
    player.letGo()
    assert(scrubs() == "20 40 34", "the run-up: " .. scrubs())
    engineJumps(8)
    run(2)
    assert(not player.busy(), "it plays on")
    -- a preview whose sign never comes
    player.preview(10)
    time = time + 1.1
    step()
    assert(player.previewed(), "given up waiting")
    player.letGo()
    engineJumps(9)
    run(2)

    -- watched parts drag without jumps
    local function watch(seconds) for _ = 1, math.ceil(seconds / 0.05) do time, world = time + 0.05, world + 0.05 frame() end end
    assert(not player.busy() and notes == 0)
    player.jump(5)
    engineJumps(10)
    run(2)
    local from = player.position()
    assert(from < 20, from)
    watch(10)
    local to, taken = player.position(), notes
    assert(taken > 50 and taken <= 150, taken .. " notes in 10 s")
    console = {}
    player.preview(from + 3)
    assert(standing and player.busy() and player.position() == from + 3, "stand-ins at once")
    local shows, show = 0, package.loaded.puppets.show
    package.loaded.puppets.show = function(...) shows = shows + 1 show(...) end
    for _ = 1, 3 do player.preview(from + 3) step() end
    frame()
    assert(shows == 1, "everything is moved once a frame, not " .. shows .. " times")
    assert(math.abs(shownX - to * 100) < 50, "it glides there from where it was")
    assert(not player.previewed(), "on its way")
    watch(1)
    assert(player.previewed() and math.abs(shownX - (from + 3) * 100) < 10, "there: " .. shownX)
    assert(scrubs() == "", "no jumps")
    assert(notes == taken, "nothing is noted from a replay that stands still")
    -- out of the watched part and back into it
    player.preview(to + 15)
    frame()
    assert(not standing and scrubs() == tostring(math.floor(to + 15)), "previews where nothing is known: " .. scrubs())
    player.preview(from + 5)
    assert(not standing, "the jump on its way ends first")
    engineJumps(11)
    player.preview(from + 5)
    assert(not player.previewed(), "nothing shown yet")
    frame()
    assert(standing and player.previewed(), "then stand-ins again, straight there")
    player.letGo()
    assert(not standing and scrubs():match("%d+$") == tostring(math.floor(from + 5 - 6)), "letting go is a whole jump: " .. scrubs())
    engineJumps(12)
    run(0.9)
    -- what is known is not noted again; pausing notes nothing
    taken = notes
    watch(1)
    assert(notes == taken, "known already")
    player.jump(50)
    engineJumps(13)
    run(2)
    player.pause(true)
    for _ = 1, 20 do time = time + 0.05 frame() end
    assert(notes <= taken + 1, "paused")

    -- kept in a file and read again
    assert(next(disk) == nil)
    player.close()
    assert(disk["a.moves"], "written when leaving")
end)
for _, name in ipairs(loaded) do package.loaded[name] = before[name] end
os.clock, LoopInGameThreadWithDelay, RegisterHook = realClock, nil, nil
if not ok then error(err, 0) end
