--[[
    The list of recorded runs, and the rules for which recordings are kept. Pure logic: the disk is behind `io`
    (files.lua in the game, a table in the tests):

        io.read() -> the list's text; nil if there is no list; nil, "locked" if it cannot be opened now
        io.write(text) -> did it work                              io.setAside() renames the list, to keep it
        io.size(file) -> bytes; nil if it is not there; nil, "locked" if it cannot be opened now
        io.remove(file) -> is it gone
        io.date() -> "2026-12-22 15:00"                            io.now() -> seconds, a whole number

    A run is { id, date, difficulty, state, saved, result, build, clips }, with state "playing", "unfinished" (it
    can be continued) or "finished". A clip is one island: { file, island, type, map, length, size, saved }; it
    has no length while it is being recorded. saved: the second at which the player saved the run, if that was on
    this island and not after the run.

    The list is text, written again after every change: a version line, one "run" line per run with its "clip"
    lines below it, and an "end" line that shows the list is complete. "trash" lines are files that could not be
    deleted yet. A damaged list must not cost anyone a saved run: it is set aside under another name and every file is
    left alone. A list that cannot be opened is read again before anything is written over it. File names contain the time, so new recordings never replace such files.
--]]
local library = {}

local FIRST, LAST = "crabreplay=1", "end=1"
local PREFIX = "crabreplay_"

-- The file with a run's stats (see stats.lua). It belongs to the run and is deleted with it.
function library.statsFile(id) return PREFIX .. id .. ".stats" end

-- The file with the positions noted from a recording (see moves.lua). It is deleted with the recording.
function library.movesFile(file) return (file:gsub("%.replay$", ".moves")) end

-- Where this run was saved in the middle of it: { island, at = seconds }, or nil.
function library.savedMoment(run)
    for _, c in ipairs(run and run.clips or {}) do if c.saved then return { island = c.island, at = c.saved } end end
end

local Library = {}
Library.__index = Library

-- log(text) is optional.
function library.new(io, log)
    return setmetatable({ io = io, log = log or function() end, runs = {}, trash = {}, run = nil, clip = nil }, Library)
end

local function line(kind, ...)
    local fields = table.pack(...)
    for i = 1, fields.n do fields[i] = tostring(fields[i] == nil and "" or fields[i]):gsub("[|\r\n]", " ") end
    return kind .. "=" .. table.concat(fields, "|", 1, fields.n)
end

local function serialize(runs, trash)
    local out = { FIRST }
    for _, file in ipairs(trash) do out[#out + 1] = line("trash", file) end
    for _, r in ipairs(runs) do
        out[#out + 1] = line("run", r.id, r.date, r.difficulty, r.state, r.saved and 1 or 0, r.result, r.build)
        for _, c in ipairs(r.clips) do
            out[#out + 1] = line("clip", c.file, c.island, c.type, c.map, c.length, c.size, c.saved)
        end
    end
    out[#out + 1] = LAST
    return table.concat(out, "\n") .. "\n"
end

-- The runs and the files to delete in this text, or nil if it is not a complete list.
local function parse(text)
    local lines = {}
    for l in text:gmatch("[^\r\n]+") do lines[#lines + 1] = l end
    if lines[1] ~= FIRST or lines[#lines] ~= LAST then return nil end
    local runs, trash = {}, {}
    for i = 2, #lines - 1 do
        local kind, rest = lines[i]:match("^(%w+)=(.*)$")
        local f = {}
        for field in ((rest or "") .. "|"):gmatch("([^|]*)|") do f[#f + 1] = field end
        if kind == "trash" then
            trash[#trash + 1] = f[1]
        elseif kind == "run" then
            if not math.tointeger(tonumber(f[1])) then return nil end
            runs[#runs + 1] = { id = math.tointeger(tonumber(f[1])), date = f[2], difficulty = f[3], state = f[4],
                saved = f[5] == "1", result = f[6] ~= "" and f[6] or nil, build = f[7] or "", clips = {} }
        elseif kind == "clip" then
            local island = tonumber(f[2])
            if #runs == 0 or not island then return nil end
            local clips = runs[#runs].clips
            clips[#clips + 1] = { file = f[1], island = math.tointeger(island) or island, type = f[3], map = f[4],
                length = tonumber(f[5]), size = tonumber(f[6]), saved = tonumber(f[7]) }
        end
    end
    return runs, trash
end

-- The list could not be opened at the start: try again, and put what happened since behind it.
function Library:readLate()
    local runs, trash, run, clip = self.runs, self.trash, self.run, self.clip
    self:load()
    self:tidy()
    table.move(runs, 1, #runs, #self.runs + 1, self.runs)
    table.move(trash, 1, #trash, #self.trash + 1, self.trash)
    self.run, self.clip = run, clip
end

function Library:write()
    if self.unread then self:readLate() end
    if self.unread then
        self.log("the list of replays cannot be opened")
        return false
    end
    if self.damaged then self.damaged = not self.io.setAside() end
    if self.damaged then return false end
    local ok = self.io.write(serialize(self.runs, self.trash))
    if not ok then self.log("the list of replays could not be written") end
    return ok and true or false
end

-- The engine goes on writing a file for a moment after a recording stops, so sizes are read again now and then.
function Library:measure(run)
    for _, c in ipairs(run and run.clips or {}) do if c ~= self.clip then c.size = self.io.size(c.file) or c.size end end
end

function Library:remove(file)
    local name = file:match("^" .. PREFIX .. "([%w_]+%.%a+)$")
    if not name or not (name:find("%.replay$") or name:find("%.stats$") or name:find("%.moves$")) then return end -- (not ours, whatever the list says)
    if not self.io.remove(file) then self.trash[#self.trash + 1] = file end
end

-- Keeps the clips that keepClip(clip) accepts and deletes the others' files.
function Library:filterClips(run, keepClip)
    local kept = {}
    for _, c in ipairs(run.clips) do
        if keepClip(c) then
            kept[#kept + 1] = c
        else
            self:remove(c.file)
            self:remove(library.movesFile(c.file))
        end
    end
    run.clips = kept
end

-- Keeps the runs that keepRun(run) accepts and deletes the others with their files.
function Library:filterRuns(keepRun)
    local kept = {}
    for _, r in ipairs(self.runs) do
        if keepRun(r) then
            kept[#kept + 1] = r
        else
            self.log(string.format("deleting the %s run of %s, %d islands", r.saved and "saved" or "unsaved", r.date, #r.clips))
            self:filterClips(r, function() return false end)
            self:remove(library.statsFile(r.id))
            if r == self.run then self.run, self.clip = nil, nil end
        end
    end
    self.runs = kept
end

-- Reads the list; changes nothing on the disk.
function Library:load()
    local text, why = self.io.read()
    self.runs, self.trash, self.run, self.clip = {}, {}, nil, nil
    self.unread, self.damaged = why == "locked", false
    if not text then return end
    local runs, trash = parse(text)
    if not runs then
        self.damaged = true
        return self.log("the list of replays is damaged; it and its recordings are left in the Demos folder")
    end
    self.runs, self.trash = runs, trash
end

-- Cleans up what a crash or a closed game left behind in a list just read.
function Library:tidy()
    local trash = self.trash
    self.trash = {}
    for _, file in ipairs(trash) do self:remove(file) end

    for _, r in ipairs(self.runs) do
        if r.state == "playing" then r.state = "unfinished" end
        local there = {}
        for _, c in ipairs(r.clips) do
            local size, why = self.io.size(c.file)
            if size or why == "locked" or not c.length then
                there[#there + 1] = c
            else
                self:remove(library.movesFile(c.file))
            end
        end
        r.clips = there -- (without the ones whose file is gone)
        self:filterClips(r, function(c) return c.length end)
        self:measure(r)
    end
    self:filterRuns(function(r) return #r.clips > 0 and (r.saved or r.state ~= "finished") end)
end

function Library:startup()
    self:load()
    local any = #self.runs + #self.trash > 0
    self:tidy()
    if any then self:write() end
end

local function numberOf(file) return tonumber(file:match("(%d+)%.replay$")) or 0 end

-- A number no run or file has used: the time, or one more than the highest so far.
function Library:nextNumber()
    local last = self.last or 0
    for _, r in ipairs(self.runs) do
        last = math.max(last, r.id)
        for _, c in ipairs(r.clips) do last = math.max(last, numberOf(c.file)) end
    end
    for _, file in ipairs(self.trash) do last = math.max(last, numberOf(file)) end
    self.last = math.max(last + 1, self.io.now())
    return self.last
end

-- Another run has begun: the ones before it are over, also when this one is not recorded (e.g. with friends).
function Library:otherRun()
    self:filterRuns(function(r) return r.saved end)
    for _, r in ipairs(self.runs) do r.state = "finished" end
    self.run, self.clip = nil, nil
    self:write()
end

-- info = { difficulty, build }
function Library:newRun(info)
    self:otherRun()
    self.run = { id = self:nextNumber(), date = self.io.date(), difficulty = info.difficulty, state = "playing",
        saved = false, build = info.build, clips = {} }
    self.clip = nil
    self.runs[#self.runs + 1] = self.run
    self:write()
    return self.run
end

-- A run continued on info.island: its recording goes on, and islands played again replace the old ones.
-- info = { difficulty, build, island }
function Library:continueRun(info)
    for i = #self.runs, 1, -1 do
        local r = self.runs[i]
        local last = r.clips[#r.clips]
        if r.state ~= "finished" and r.difficulty == info.difficulty and last and last.island >= info.island - 1 then
            self:filterClips(r, function(c) return c.island < info.island end)
            r.state = "playing"
            self.run, self.clip = r, nil
            self:write()
            return r
        end
    end
    return self:newRun(info)
end

-- Notes a recording about to start; returns its file name, or nil if it cannot be noted (or there is no run).
-- info = { island, type, map }; the map may follow with setMap
function Library:beginClip(info)
    if not self.run then return nil end
    self:dropClip()
    local file = string.format("%s%d_%03d_%d.replay", PREFIX, self.run.id, info.island, self:nextNumber())
    self.clip = { file = file, island = info.island, type = info.type, map = info.map }
    table.insert(self.run.clips, self.clip)
    if not self:write() then
        self:dropClip()
        return nil
    end
    return file
end

function Library:setMap(map)
    if self.clip then self.clip.map = map end
end

-- The recording has stopped; length in seconds. Without its map it could not be played: then it is dropped.
function Library:endClip(length)
    if not self.clip then return end
    if not self.clip.map then return self:dropClip() end
    self.clip.length = length
    self.clip = nil
    self:measure(self.run)
    self:write()
end

-- The recording did not work: forget it.
function Library:dropClip()
    local dropped = self.clip
    if not dropped then return end
    self.clip = nil
    self:filterClips(self.run, function(c) return c ~= dropped end)
    self:write()
end

-- The player wants to keep the current run: "saved", "already", "failed" (the disk), or nil without a run.
-- at: the second of the island being recorded; saving in the middle of a run marks that moment.
function Library:save(at)
    if not self.run then return nil end
    if self.run.saved then return "already" end
    self.run.saved = true
    local clip = self.run.state ~= "finished" and (self.clip or self.run.clips[#self.run.clips]) or nil
    if clip then clip.saved = clip == self.clip and at or clip.length end -- (between islands: the end of the last one)
    if self:write() then return "saved" end
    self.run.saved = false
    if clip then clip.saved = nil end
    return "failed"
end

-- The run ended ("win" or "loss"); it can still be saved until the lobby.
function Library:finish(result)
    if not self.run then return end
    self.run.state, self.run.result = "finished", result
    self:write()
end

-- Back in the lobby. info = { fromRun = a run was just left, canContinue = the game offers to continue it,
-- won = it had reached the victory island }
function Library:lobby(info)
    local run = self.run
    if run and run.state == "playing" and info.fromRun then
        run.state = info.canContinue and "unfinished" or "finished"
        if info.won then run.result = "win" end
    end
    self:filterRuns(function(r) return #r.clips > 0 and (r.saved or r.state ~= "finished") end)
    self.run, self.clip = nil, nil
    self:measure(run)
    self:write()
end

function Library:current() return self.run end

-- The saved runs, newest first.
function Library:saved()
    local list = {}
    for i = #self.runs, 1, -1 do if self.runs[i].saved then list[#list + 1] = self.runs[i] end end
    return list
end

function Library:delete(id)
    self:filterRuns(function(r) return r.id ~= id end)
    self:write()
end

return library
