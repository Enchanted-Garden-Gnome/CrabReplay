-- For a rewind: which values does the game give its effects, and when do they change? Follows crystals and health from
-- their first moment, and shows the values of every other kind of effect once. Uses recordings (REUSE).
local drive, list = require("drive"), require("list")
require("settings").read(nil)
local player, camera, game = require("player"), require("camera"), require("game")
local ISLAND, FROM, WINDOW = tonumber(drive.options.ISLAND) or 18, tonumber(drive.options.FROM) or 11, tonumber(drive.options.WINDOW) or 3
local clip
for _, run in ipairs(list.runs()) do for _, c in ipairs(run.clips) do if c.map and c.island == ISLAND then clip = c end end end
if not clip then return drive.finish(false, "no such island") end
local function name(o) return game.valid(o) and o:GetFName():ToString() or "-" end

-- the values an effect was given: name=value, from the bytes the engine keeps them in
local function values(c)
    local store = c.OverrideParameters
    local bytes, out = {}, {}
    store.ParameterData:ForEach(function(i, b) bytes[i] = b:get() end)
    store.SortedParameterOffsets:ForEach(function(_, v)
        local var = v:get()
        local at, parts = var.Offset, {}
        for k = 0, 2 do
            local b = at + k * 4
            if bytes[b + 4] then
                local raw = string.char(bytes[b + 1], bytes[b + 2], bytes[b + 3], bytes[b + 4])
                parts[#parts + 1] = string.format("%.4g", (string.unpack("<f", raw)))
            end
        end
        out[#out + 1] = var.Name:ToString() .. "@" .. at .. "=" .. table.concat(parts, ",")
    end)
    return table.concat(out, " ")
end
local followed, kinds, told, begin, opened, failed = {}, {}, 0, nil, false, nil
local onFrame
LoopInGameThreadWithDelay(1, function()
    if not onFrame then return end
    local ok, err = pcall(onFrame)
    if not ok then onFrame = nil failed = tostring(err) end
end)
drive.run{
    { "wait for the lobby", drive.inLobby, 90 }, { "let it settle", function(t) return t >= 3 end },
    { "open", function() player.open({ clip }, 1, { onClip = function() camera.start() opened = true end, onEnd = function() camera.stop() opened = false end }, FROM) return true end },
    { "it plays", function(t) return t > 1 and opened and not player.busy() end, 30 },
    { "follow", function(t)
        if t == 0 then
            player.speed(0.2)
            game.console("gc.TimeBetweenPurgingPendingKillObjects 3600")
            begin = player.position()
            local first = true
            onFrame = function()
                local at = player.position() - begin
                for _, c in ipairs(game.all("NiagaraComponent")) do
                    local kind = name(c.Asset)
                    if c:IsActive() and not kinds[kind] then
                        kinds[kind] = true
                        drive.log("KIND %s: %s", kind, values(c))
                    end
                    if kind == "FX_Crystals" or kind == "FX_Pickup_Health" then
                        local key = c:GetAddress()
                        local f = followed[key]
                        if not f then
                            f = { n = 0, new = not first }
                            followed[key] = f
                            if f.new and told < 5 then told = told + 1 f.id = told end
                        end
                        if f.id then
                            local owner = c:GetOwner()
                            local l = c:K2_GetComponentLocation()
                            local v = values(c)
                            local line = string.format("active %s visible %s owner %s | %s", tostring(c:IsActive()), tostring(c.bVisible), game.valid(owner) and "there" or "gone", v)
                            local moved = f.x and (l.X - f.x) ^ 2 + (l.Y - f.y) ^ 2 + (l.Z - f.z) ^ 2 > 2500
                            if (line ~= f.line or moved) and f.n < 14 then
                                f.line, f.n, f.x, f.y, f.z = line, f.n + 1, l.X, l.Y, l.Z
                                drive.log("AT %.3f %s %d at %.0f %.0f %.0f %s", at, kind, f.id, l.X, l.Y, l.Z, line)
                            end
                        end
                    end
                end
                first = false
                if at >= WINDOW then onFrame = nil end
            end
            return
        end
        return not onFrame
    end, 40 },
    { "leave", function() if failed then drive.check(false, "a frame", failed) end player.close() return true end },
    { "back in the lobby", function(t) return t >= 1 and not opened and drive.inLobby() end, 30 },
    { "done", function() return drive.check(true, "looked") or true end },
}
