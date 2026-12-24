-- Where everything was: filled in while watching, in any order; asked for while dragging; kept in a file.
local moves = require("moves")
local function near(a, b) return math.abs(a - b) < 0.01 end
local function note(x, enemies, bullets)
    return { crab = { x = x, y = 0, z = 0, yaw = x % 360 }, enemies = enemies or {}, bullets = bullets or {} }
end

local m = moves.new()
assert(not m:known(5) and not m:at(5), "nothing yet")
assert(m:wants(5), "so it wants everything")

-- watched from 10 to 12
local crabLook = m:look("e", "a slug")
assert(m:look("e", "a slug") == crabLook and m:look("e", "a red slug") ~= crabLook, "equal looks are kept once")
for i = 0, 20 do m:add(10 + i / 10, note(i * 10, { { id = 7, look = crabLook, x = i, y = -5, z = 2, yaw = 350 + i } })) end
assert(m:known(10) and m:known(11.234) and m:known(12) and not m:known(20) and not m:known(5))
assert(m:known(12.3), "the moment just reached is known, too")
assert(not m:wants(11) and m:wants(13), "it does not want the same again")

-- in between two notes
local now = m:at(11.05)
assert(near(now.crab.x, 105) and near(now.enemies[7].x, 10.5), "half way: " .. now.crab.x)
assert(near((now.enemies[7].yaw - 0.5) % 360, 0), "turning past 360 takes the short way: " .. now.enemies[7].yaw)
assert(now.enemies[7].look == crabLook and near(now.enemies[7].y, -5))

-- a bullet used again far away does not fly across the island; one that is gone stops
local b = m:look("b", "fire")
m:add(12.1, note(0, {}, { { id = 1, look = b, x = 0, y = 0, z = 0 }, { id = 2, look = b, x = 0, y = 0, z = 0 } }))
m:add(12.2, note(0, {}, { { id = 1, look = b, x = 90000, y = 0, z = 0 } }))
now = m:at(12.15)
assert(now.bullets[1].x == 0 and now.bullets[2] and not m:at(12.2).bullets[2])

-- an earlier part watched later, up to the known one, and a part after a hole
for i = 0, 39 do m:add(6 + i / 10, note(1000)) end
assert(m:known(6) and m:known(9.95) and near(m:at(9.95).crab.x, 1000), "no gliding from one stretch into the next")
m:add(30, note(5)) m:add(30.1, note(5)) m:add(33, note(6)) m:add(33.1, note(6))
assert(not m:known(31.5), "a hole stays a hole")
m:add(11, note(-1))
assert(near(m:at(11).crab.x, 100), "what is known is not written over")

-- odd numbers from the game must not break it
m:add(40, { crab = { x = 0 / 0, y = 1e12, z = -1e12, yaw = -725 }, enemies = {}, bullets = {} })
assert(m:at(40).crab.x == 0)

-- a slow moment leaves a gap in what is watched, but things still glide over it; after a jump they do not
m:add(60, note(0)) m:add(60.9, note(900))
assert(near(m:at(60.45).crab.x, 450), "over a slow moment")
m:cut() m:add(61.5, note(5000))
assert(near(m:at(61.1).crab.x, 900), "not over a jump")

-- the file
assert(m.changed)
local text = m:text()
assert(not m.changed, "written")
local c = assert(moves.read(text))
assert(not c.changed and near(c:at(11.05).crab.x, 105) and c:at(11.05).enemies[7].look == crabLook and not c:known(31.5))
local kind, what = c:lookOf(b)
assert(kind == "b" and what == "fire" and c:look("b", "fire") == b, "the looks are there, too")
c:add(50, note(1))
assert(c:known(50) and c.changed, "it can be continued")
assert(not moves.read(nil) and not moves.read("") and not moves.read("something else"))
for _, cut in ipairs{ 5, 30, #text // 2, #text - 1 } do assert(not moves.read(text:sub(1, cut)), "cut off at " .. cut) end
assert(not moves.read(text .. "x"))
