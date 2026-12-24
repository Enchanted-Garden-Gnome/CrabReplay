-- Dragging over a part that was watched before, with the mod's own controls and a simulated mouse. Uses recordings made
-- before (REUSE), of island ISLAND. Start 1: what noting costs while watching (noting is switched on and off every half
-- second and the frame rates are compared), dragging, letting go. Start 2: the same moments from the file.
-- NEXT=island: also goes on to that one and back.
-- QUICK=1: only the numbers. SPEED: how fast it is watched. FROM, WATCH: the seconds watched first. SHOTS=60: a film of the drag (d_) instead of its frame rate.
local drive, list = require("drive"), require("list")
require("settings").read(nil)
local player, camera, bar, game, ui = require("player"), require("camera"), require("bar"), require("game"), require("ui")
local scout, puppets, files, library = require("scout"), require("puppets"), require("files"), require("library")
local o = drive.options
local ISLAND, FROM, WATCH, SHOTS = tonumber(o.ISLAND) or 18, tonumber(o.FROM) or 10, math.max(10, tonumber(o.WATCH) or 12), tonumber(o.SHOTS)
local DRAG = 4 -- seconds
local second = o.AGAIN == "1" -- (REUSE makes the first start number 2)
local clip, other
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do
    if c.map and c.island == ISLAND then clip = c elseif c.map and c.island == tonumber(o.NEXT) then other = c end
end end
if not clip then return drive.finish(false, "there is no such recording") end
local FILE = library.movesFile(clip.file)

local held, part = false, 0 -- the mouse: is the button down, and where on the timeline (0 to 1)
function game.keyDown(_, name) return name == "LeftMouseButton" and held end
function ui.mouse() local t = bar.timeline() return t.x + t.w * part, t.y + t.h / 2 end
local jumps, console = 0, game.console
function game.console(command) if command:find("demoscrub", 1, true) then jumps = jumps + 1 end return console(command) end

-- what noting costs
local noting, notes, noteTime, things, noteMost = true, 0, 0, 0, 0
local note, begin, show = scout.note, puppets.start, puppets.show
local store_
function scout.note(store)
    store_ = store
    if not noting then return nil end
    local t = os.clock()
    local n = note(store)
    noteMost = math.max(noteMost, os.clock() - t)
    if n then notes, noteTime, things = notes + 1, noteTime + os.clock() - t, #n.enemies + #n.bullets end
    return n
end
local startTime, shows, showTime, showMost = 0, 0, 0, 0
function puppets.start(store) local t = os.clock() begin(store) startTime = os.clock() - t end
function puppets.show(n, at)
    local t = os.clock()
    show(n, at)
    t = os.clock() - t
    shows, showTime, showMost = shows + 1, showTime + t, math.max(showMost, t)
end

local stop = puppets.stop
function puppets.stop() drive.log("the stand-ins are taken away") stop() end
local onFrame, opened = nil, false
LoopInGameThreadWithDelay(1, function()
    if not onFrame then return end
    local ok, err = pcall(onFrame)
    if not ok then onFrame = nil drive.check(false, "a frame of the test", tostring(err)) end
end)
local function shot(name) drive.log("SHOT %s", name) console("shot showui") end
local function hand(t) -- 8 s forward and most of it back
    local function ease(x) return x * x * (3 - 2 * x) end
    local at = t < DRAG / 2 and 8 * ease(t / (DRAG / 2)) or 8 - 6 * ease(math.min(1, t / (DRAG / 2) - 1))
    return (FROM + 1 + at) / clip.length
end
local function visible(class) local n = 0 for _, c in ipairs(game.all(class)) do if c.bVisible then n = n + 1 end end return n end

local steps = {
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function()
        drive.log("island %d: %.0f s, %.1f MB; positions: %s bytes", clip.island, clip.length, clip.size / 1e6, tostring(files.io().size(FILE)))
        bar.start()
        player.open({ clip, other }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() bar.stop() opened = false end }, FROM)
        return true
    end },
    { "it plays", function() return opened and not player.busy() end, 30 },
}
local function add(name, f, seconds) steps[#steps + 1] = { name, f, seconds } end

if not second then add("watch", function(t)
    if t == 0 then
        player.speed(tonumber(o.SPEED) or 1)
        local last, frames, spent = os.clock(), { [true] = 0, [false] = 0 }, { [true] = 0, [false] = 0 }
        local start, compared = player.position(), false
        onFrame = function()
            local now = os.clock()
            frames[noting], spent[noting], last = frames[noting] + 1, spent[noting] + now - last, now
            local at = player.position() - start
            if at < WATCH then return end
            if not compared then -- (then the part after it with and without, half a second each)
                compared = true
                drive.log("noting: %d notes in %.0f s, %.1f ms each, at most %.0f, %d things in the last; %.0f frames a second", notes, WATCH, noteTime / math.max(1, notes) * 1000, noteMost * 1000, things, frames[true] / spent[true])
                frames, spent = { [true] = 0, [false] = 0 }, { [true] = 0, [false] = 0 }
            end
            noting = math.floor(now * 2) % 2 == 0
            if at >= WATCH + (o.QUICK and 0 or 8) or player.position() > clip.length - 2 then
                onFrame, noting = nil, true
                drive.log("frames a second with noting %.1f, without %.1f", frames[true] / spent[true], frames[false] / spent[false])
            end
        end
        return
    end
    if onFrame then return end
    drive.check(notes > WATCH * 4, "enough notes", notes .. "")
    local holes = {}
    for at = math.floor(FROM + 1) * 10, math.floor(player.position() * 10) - 5 do if not store_:known(at / 10) then holes[#holes + 1] = at / 10 end end
    drive.check(#holes == 0, "no holes in it", table.concat(holes, " "))
    return true
end, 90) end

local before
add("press", function(t)
    if t == 0 then before = visible("NiagaraComponent") jumps, held, part = 0, true, hand(0) return end
    if t < 1.5 then return end
    local used, all = puppets.count()
    drive.log("start %.0f ms, first pictures at most %.0f ms, %d stand-ins (%d made)", startTime * 1000, showMost * 1000, used, all)
    drive.check(used > 0, "stand-ins", used .. "")
    shows, showTime, showMost = 0, 0, 0
    return true
end)
add("drag", function(t)
    if t == 0 then
        local start, frames, last, worst, i, wait = os.clock(), 0, os.clock(), 0, 0, false
        onFrame = function()
            local now = os.clock()
            frames, worst, last = frames + 1, math.max(worst, now - last), now
            if SHOTS then
                part, wait = hand(i / SHOTS), not wait
                if not wait then shot(string.format("d_%03d", i)) i = i + 1 end
            else part = hand(now - start) end
            if SHOTS and i <= DRAG * SHOTS or not SHOTS and now - start < DRAG then return end
            onFrame = nil
            local used, all = puppets.count()
            drive.log("DRAGGING: %.0f frames a second, worst %.0f ms; moving takes %.1f ms, at most %.0f; %d stand-ins (%d made)",
                frames / (now - start), worst * 1000, showTime / shows * 1000, showMost * 1000, used, all)
        end
        return
    end
    if onFrame then return end
    drive.check(jumps == 0, "no jumps while dragging", jumps .. "")
    return true
end, 120)
if not SHOTS then add("hold still", function(t) -- (nothing of the replay itself may appear meanwhile)
    if t < 6 then return end
    local n, which = 0, nil -- (dead enemies on their way out stay "shown", without a picture)
    for _, c in ipairs(game.all("NiagaraComponent")) do
        if c.bVisible and c:IsActive() and not c:GetFullName():find(".NiagaraActor", 1, true) then n, which = n + 1, c.Asset:GetFullName() end
    end
    for _, e in ipairs(game.all("CrabEnemyC")) do if not e.bHidden and not e.bIsEliminated then n, which = n + 1, e:GetFullName() end end
    for _, b in ipairs(game.all("CrabProjectile")) do if not b.bHidden then n, which = n + 1, b:GetFullName() end end
    drive.check(n == 0, "only stand-ins after holding still", n .. " others" .. (which and ", like " .. which or ""))
    return true
end) end
local target, let
add("let go", function(t)
    if t == 0 then shot("1_drag") return end
    if t == 0.5 then
        target, held, let = part * clip.length, false, os.clock()
        onFrame = function() if jumps > 0 and not player.busy() then onFrame = nil let = os.clock() - let end end
        return
    end
    if onFrame then return end
    drive.check(let < 3, "it plays on", string.format("after %.1f s", let))
    drive.check(math.abs(player.position() - target) < 2, "from there", string.format("%.1f s, %.1f s", target, player.position()))
    local used, all = puppets.count()
    drive.check(all == 0 and #game.all("SkeletalMeshActor") == 0, "no stand-ins left")
    drive.log("effects on screen: %d before, %d now", before, visible("NiagaraComponent"))
    shot("2_after")
    return true
end, 20)
if not SHOTS and not o.QUICK then
    for i = 1, 3 do add("again " .. i, function(t)
        if t < 1 then return end
        if t == 1 then held, part = true, (FROM + 2 * i) / clip.length return end
        if t < 2 then return end
        held = false
        return t >= 2.5 and not player.busy()
    end, 15) end
    add("into the unknown and back", function(t)
        if t < 1 then return end
        if t == 1 then jumps, held, part = 0, true, (FROM + 2) / clip.length return end
        if t == 2 then drive.check(jumps == 0 and puppets.count() > 0, "stand-ins") part = 0.05 return end
        if t == 3 then drive.check(jumps > 0 and puppets.count() == 0, "previews where nothing is known", jumps .. "") part = (FROM + 3) / clip.length return end
        if t == 4 then drive.check(puppets.count() > 0, "stand-ins again") held = false end
        return t > 4.5 and not player.busy()
    end, 15)
end
if o.NEXT then -- on to another island and back: each has its own positions
    local function dragBack(name, by)
        local at
        add(name, function(t)
            if t == 0 then at, jumps, held, part = player.position(), 0, true, (player.position() - by) / player.length() return end
            if t < 1.5 then return end
            drive.check(jumps == 0 and puppets.count() > 0, name, string.format("island %d, %.1f of %.1f s, %d stand-ins, %d jumps", player.clip().island, player.position(), at, puppets.count(), jumps))
            shot(name:gsub(" ", "_"))
            held = false
            return true
        end)
        add("it plays on", function(t) return t > 0.5 and not player.busy() end)
    end
    add("next island", function(t) if t == 0 then player.nextClip() end return t > 1 and not player.busy() and player.index() == 2 and player.position() > 5 end, 40)
    dragBack("drag on the next one", 3)
    add("leave in the middle of a drag", function(t) if t == 0 then held, part = true, 3 / player.length() return end held = t < 1 if t == 1 then player.previousClip() end return t > 2 and not player.busy() and player.index() == 1 end, 40)
    add("to the watched part", function(t) if t == 0 then player.jump(FROM + 6) return end return not player.busy() end)
    dragBack("drag on the first one again", 4)
end
add("leave", function() player.close() return true end)
add("back in the lobby", function(t)
    if t < 1 or opened or not drive.inLobby() then return end
    drive.check((files.io().size(FILE) or 0) > 1000, "the positions are kept", tostring(files.io().size(FILE)) .. " bytes")
    return true
end, 30)
if not second and not SHOTS and not o.QUICK then
    add("open it again, from the file", function(t)
        if t == 0 then noting = false player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() bar.stop() opened = false end }, 1) bar.start() return end
        if not opened or player.busy() and not held then return end
        if not held then jumps, held, part = 0, true, hand(1) before = t return end
        if t < before + 1.5 then return end
        local used = puppets.count()
        drive.check(used > 0 and jumps == 0, "stand-ins from the file", used .. "")
        if not o.pictured then o.pictured = true shot("3_from_file") return end
        held = false
        player.close()
        return true
    end, 40)
    add("back again", function(t) return t >= 1 and not opened and drive.inLobby() end, 30)
end
drive.run(steps)
