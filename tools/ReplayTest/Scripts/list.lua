-- The mod's list of recordings as it is on disk right now, read with the mod's own library.
local list = {}
local library, files = require("library"), require("files")

function list.runs()
    local io = files.io()
    local copy = library.new({ read = io.read, size = io.size, date = io.date, now = io.now,
        write = function() return true end, remove = function() return true end })
    copy:load()
    return copy.runs
end

function list.fileSize(file) return files.io().size(file) end

return list
