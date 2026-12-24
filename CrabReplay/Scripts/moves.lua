--[[
    Where everything was on one island: notes of the crab, the enemies and the bullets, made while a replay is watched
    (scout.lua) and used while dragging on the timeline (puppets.lua). Pure logic.

    A note is { crab = { x, y, z, yaw }, enemies = { thing, ... }, bullets = { thing, ... } } with things
    { id, look, x, y, z, yaw }; bullets have no yaw. The id says which things of two notes in a row are the same one.
    A look is a number for a text that says what the thing looks like, see look().

    What was watched in one go is a stretch. There can be holes between stretches. Notes are kept packed, as an island
    can have a hundred thousand positions; the file is the same with a header.
--]]
local moves = {}

local HEADER, END = "crabreplay moves 1\n", "end"
local EDGE = 0.6      -- this close to a note, a moment counts as known
local APART = 1       -- notes further apart are not one stretch
local FASTEST = 15000 -- units per second; a thing that is faster has been used again elsewhere

local Moves = {}
Moves.__index = Moves

-- stretches: { { times = { seconds, ... }, notes = { packed, ... } }, ... } in the order of their times
function moves.new() return setmetatable({ looks = {}, numbers = {}, stretches = {}, changed = false }, Moves) end

-- The number for this look. kind: "e" for an enemy, "b" for a bullet.
function Moves:look(kind, text)
    local key = kind .. text
    if not self.numbers[key] then
        self.looks[#self.looks + 1] = key
        self.numbers[key] = #self.looks
    end
    return self.numbers[key]
end

function Moves:lookOf(number)
    local key = self.looks[number]
    if key then return key:sub(1, 1), key:sub(2) end
end

local LIMIT = 8000000 -- (what fits in three bytes)
local function whole(x)
    if x ~= x then return 0 end -- (not a number)
    return math.floor(math.max(-LIMIT, math.min(LIMIT, x)) + 0.5)
end
local function angle(degrees) return degrees ~= degrees and 0 or math.floor(degrees % 360 * 100) end

local CRAB, COUNTS, ENEMY, BULLET = "<i3i3i3I2", "<I2I2", "<I2I2i3i3i3I2", "<I2I2i3i3i3"
local function pack(note)
    local c = note.crab
    local out = { CRAB:pack(whole(c.x), whole(c.y), whole(c.z), angle(c.yaw)), COUNTS:pack(#note.enemies, #note.bullets) }
    for _, e in ipairs(note.enemies) do out[#out + 1] = ENEMY:pack(e.id, e.look, whole(e.x), whole(e.y), whole(e.z), angle(e.yaw)) end
    for _, b in ipairs(note.bullets) do out[#out + 1] = BULLET:pack(b.id, b.look, whole(b.x), whole(b.y), whole(b.z)) end
    return table.concat(out)
end

-- (here the things are by their id)
local function unpack(text)
    local x, y, z, yaw, at = CRAB:unpack(text)
    local note = { crab = { x = x, y = y, z = z, yaw = yaw / 100 }, enemies = {}, bullets = {} }
    local enemies, bullets
    enemies, bullets, at = COUNTS:unpack(text, at)
    local id, look
    for _ = 1, enemies do
        id, look, x, y, z, yaw, at = ENEMY:unpack(text, at)
        note.enemies[id] = { look = look, x = x, y = y, z = z, yaw = yaw / 100 }
    end
    for _ = 1, bullets do
        id, look, x, y, z, at = BULLET:unpack(text, at)
        note.bullets[id] = { look = look, x = x, y = y, z = z }
    end
    return note
end

-- The stretch around or before this moment and the one after that, as numbers (0: none before).
function Moves:find(at)
    local before = 0
    for i, s in ipairs(self.stretches) do if s.times[1] <= at then before = i end end
    return before
end

-- Is this moment still missing?
function Moves:wants(at)
    local s = self.stretches[self:find(at)]
    return not s or at > s.times[#s.times]
end

function Moves:add(at, note)
    if not self:wants(at) then return end
    local before = self:find(at)
    local s = self.stretches[before]
    -- (a note right behind a stretch continues it, but only if the stretch is the one being watched: ids are its own)
    if not s or s ~= self.current or at - s.times[#s.times] > APART then
        s = { times = {}, notes = {} }
        table.insert(self.stretches, before + 1, s)
        self.current = s
    end
    s.times[#s.times + 1], s.notes[#s.notes + 1] = at, pack(note)
    self.changed = true
end

-- What comes next was not watched in one go with what came before.
function Moves:cut() self.current = nil end

-- The notes before and after this moment, and how far it is between them (0 to 1); nil if it is not known.
function Moves:around(at)
    local before = self:find(at)
    local s, after = self.stretches[before], self.stretches[before + 1]
    if s and at <= s.times[#s.times] then
        local low, high = 1, #s.times
        while low < high do
            local middle = (low + high + 1) // 2
            if s.times[middle] <= at then low = middle else high = middle - 1 end
        end
        local a, b = s.times[low], s.times[low + 1]
        if not b then return s.notes[low], nil, 0, 0 end
        return s.notes[low], s.notes[low + 1], (at - a) / (b - a), b - a
    end
    local since = s and at - s.times[#s.times] or math.huge
    local til = after and after.times[1] - at or math.huge
    if math.min(since, til) > EDGE then return nil end
    if since <= til then return s.notes[#s.notes], nil, 0, 0 end
    return after.notes[1], nil, 0, 0
end

function Moves:known(at) return self:around(at) ~= nil end

local function between(a, b, k, most)
    if not b or (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2 > most ^ 2 then return a end
    return { look = a.look, x = a.x + (b.x - a.x) * k, y = a.y + (b.y - a.y) * k, z = a.z + (b.z - a.z) * k,
        yaw = a.yaw and a.yaw + ((b.yaw - a.yaw + 180) % 360 - 180) * k }
end

function Moves:unpacked(text) -- (keeps the last two: a drag asks for the same ones many times)
    local kept = self.kept or {}
    for _, k in ipairs(kept) do if k.text == text then return k.note end end
    self.kept = { { text = text, note = unpack(text) }, kept[1] }
    return self.kept[1].note
end

-- Where everything was at this moment: a note with its things by their id. nil if it is not known.
function Moves:at(at)
    local a, b, k, apart = self:around(at)
    if not a then return nil end
    a, b = self:unpacked(a), b and self:unpacked(b)
    if not b then return a end
    local most = math.max(1500, FASTEST * apart)
    local note = { crab = between(a.crab, b.crab, k, most), enemies = {}, bullets = {} }
    for id, e in pairs(a.enemies) do note.enemies[id] = between(e, b.enemies[id], k, most) end
    for id, e in pairs(a.bullets) do note.bullets[id] = between(e, b.bullets[id], k, most) end
    return note
end

-- Everything as the text of a file.
function Moves:text()
    local out = { HEADER, ("<I4I4"):pack(#self.looks, #self.stretches) }
    for _, look in ipairs(self.looks) do out[#out + 1] = ("<s4"):pack(look) end
    for _, s in ipairs(self.stretches) do
        out[#out + 1] = ("<I4"):pack(#s.times)
        for i, at in ipairs(s.times) do out[#out + 1] = ("<fs4"):pack(at, s.notes[i]) end
    end
    out[#out + 1] = END
    self.changed = false
    return table.concat(out)
end

-- Reads such a text; nil if it is not a whole one.
function moves.read(text)
    if not text or text:sub(1, #HEADER) ~= HEADER or text:sub(-#END) ~= END then return nil end
    local m = moves.new()
    local ok, at = pcall(function()
        local looks, stretches, next = ("<I4I4"):unpack(text, #HEADER + 1)
        for i = 1, looks do
            m.looks[i], next = ("<s4"):unpack(text, next)
            m.numbers[m.looks[i]] = i
        end
        for i = 1, stretches do
            local count
            count, next = ("<I4"):unpack(text, next)
            local s = { times = {}, notes = {} }
            for n = 1, count do s.times[n], s.notes[n], next = ("<fs4"):unpack(text, next) end
            m.stretches[i] = s
        end
        return next
    end)
    return ok and at == #text - #END + 1 and m or nil
end

return moves
