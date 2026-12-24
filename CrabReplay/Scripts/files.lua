--[[
    The files on disk: recordings and the list of them, in the folder where the game keeps recordings
    (%LOCALAPPDATA%\CrabChampions\Saved\Demos). Lua cannot create that folder; the first recording does (see
    recorder.prepare).
--]]
local files = {}

files.folder = (os.getenv("LOCALAPPDATA") or ""):gsub("\\", "/") .. "/CrabChampions/Saved/Demos/"
local LIST = files.folder .. "crabreplay_runs.txt"
local NEW = files.folder .. "crabreplay_runs.new"

-- (2: there is no such file; anything else can be for a moment only, e.g. while another program reads it)
local function notOpen(code) return nil, code ~= 2 and "locked" or nil end

-- The whole text of a file; nil if there is none; nil, "locked" if it cannot be opened now.
function files.read(path)
    local f, _, code = io.open(path, "rb")
    if not f then return notOpen(code) end
    local text = f:read("a")
    f:close()
    return text or ""
end

local function writeTo(path, text)
    local f = io.open(path, "wb")
    if not f then return false end
    local ok = f:write(text)
    return f:close() and ok and true or false
end

local function write(text)
    if not writeTo(NEW, text) then return false end
    os.remove(LIST) -- (Windows does not rename over a file; if the game dies here, read() finds the new one)
    return os.rename(NEW, LIST) and true or false
end

local function size(file)
    local f, _, code = io.open(files.folder .. file, "rb")
    if not f then return notOpen(code) end
    local bytes = f:seek("end")
    f:close()
    return bytes
end

local function remove(file)
    local ok, _, code = os.remove(files.folder .. file)
    return ok ~= nil or code == 2 -- 2: it was not there
end

-- Can files be made in the folder? (false until it exists)
function files.ready()
    local path = files.folder .. "crabreplay_check.txt"
    local f = io.open(path, "wb")
    if not f then return false end
    f:close()
    os.remove(path)
    return true
end

-- Writes a whole file; did it work?
files.write = writeTo

-- The stats of a run; the name comes from library.statsFile. A file cut off by a crash is seen as damaged.
function files.readStats(name) return files.read(files.folder .. name) end
function files.writeStats(name, text) return writeTo(files.folder .. name, text) end

-- The positions noted from a recording; the name comes from library.movesFile.
files.readMoves, files.writeMoves = files.readStats, files.writeStats

-- What the library needs (see library.lua).
function files.io()
    return {
        read = function()
            local text, why = files.read(LIST)
            if text or why then return text, why end
            return files.read(NEW)
        end,
        setAside = function()
            local name = files.folder .. "crabreplay_damaged_" .. os.time() .. ".txt"
            return (os.rename(LIST, name) or os.rename(NEW, name)) and true or false
        end,
        write = write,
        size = size,
        remove = remove,
        date = function() return os.date("%Y-%m-%d %H:%M") end,
        now = os.time,
    }
end

return files
