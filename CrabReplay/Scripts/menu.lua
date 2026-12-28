--[[
    The replay menu. In the lobby: the saved runs, the islands of one run, and the settings (options.lua). During a run:
    the run being played and the settings, but no replays, as watching one would end the run. It draws and
    tells main.lua what was chosen; the list itself belongs to library.lua. Every change of page builds the screen anew.
--]]
local game = require("game")
local ui = require("ui")
local playback = require("playback")
local library = require("library")
local settings = require("settings")
local keys = require("keys")
local options = require("options")
local menu = {}

local PER_PAGE = 8
local WIDTH, HEIGHT, PAD = 980, 780, 28
local ROW, GAP = 62, 8
local LAYER = 100

-- "win" -> "Win"; a run without a result can still be continued, or was left.
local function resultText(run)
    if run.result then return run.result == "win" and "Win" or "Loss" end
    return run.state == "finished" and "Left" or "Unfinished"
end

-- What the list says about each run: { { id, title, detail }, ... }. build: the game's version now.
function menu.rows(runs, build)
    local rows = {}
    for i, run in ipairs(runs) do
        local seconds, bytes = 0, 0
        for _, c in ipairs(run.clips) do seconds, bytes = seconds + (c.length or 0), bytes + (c.size or 0) end
        local detail = string.format("%d island%s  %s  %.0f MB", #run.clips, #run.clips == 1 and "" or "s", playback.clock(seconds), bytes / 1e6)
        local moment = library.savedMoment(run)
        if moment then detail = string.format("%s  saved on island %d at %s", detail, moment.island, playback.clock(moment.at)) end
        if run.build ~= build then detail = detail .. "  made with another game version" end
        rows[i] = { id = run.id, title = string.format("%s  %s  %s", run.date, run.difficulty, resultText(run)), detail = detail }
    end
    return rows
end

-- "Tropical_Arena_B" -> "Tropical"
function menu.place(clip) return (clip.map or ""):match("^[^_]+") or "" end

function menu.islandRows(run)
    local rows = {}
    for i, c in ipairs(run.clips) do
        rows[i] = string.format("Island %d  %s  %s  %s", c.island, menu.place(c), c.type, playback.clock(c.length or 0))
    end
    return rows
end

-- For the island on which the run was saved in the middle of it.
function menu.savedText(clip) return clip.saved and "Saved here at " .. playback.clock(clip.saved) or nil end

-- What the menu says during a run. run: the one being recorded, or nil; how: "on", "stopped", "failed" or "off".
local HOW = { on = "This run is being recorded.", stopped = "Recording is stopped for this run. The next run is recorded again.",
    failed = "Recording failed for this run.", off = "Recording is off. You can turn it on in the lobby." }
function menu.now(run, how)
    local title = run and string.format("%s  %d island%s", run.difficulty, #run.clips, #run.clips == 1 and "" or "s") or ""
    if run and #run.clips > 0 then title = title .. (run.saved and "  Replay saved" or "  Replay not saved") end
    return { title = title, status = HOW[how] }
end

function menu.pages(count) return math.max(1, math.ceil(count / PER_PAGE)) end

local open     -- { actions, runId, page, runPage, asking, settings, buttons, controller }; nil while closed

local function currentRun()
    for _, run in ipairs(open.actions.runs()) do if run.id == open.runId then return run end end
end

-- The page during a run. kit: see options.draw.
local function drawRun(kit)
    local run, how, hasStats = open.actions.now()
    local screen, button, left, y, inner = kit.screen, kit.button, kit.left, kit.y, kit.inner
    local says = menu.now(run, how)
    ui.label(screen, left, y + 26, inner - 170, 44, 28, ui.TEXT, "This run")
    button(left + inner - 150, y + 20, 150, 52, 19, "Settings", { "settings" })
    ui.label(screen, left, y + 190, inner, 36, 22, ui.TEXT, says.title, "title", true)
    ui.label(screen, left, y + 236, inner, 30, 16, how == "on" and ui.DIM or ui.WARN, says.status, "text", true)
    local x, w, rowY = left + (inner - 360) / 2, 360, y + 300
    local function row(text, act, on, ...)
        ui.enable(button(x, rowY, w, 60, 20, text, act, ...), on)
        rowY = rowY + 74
    end
    if run and #run.clips > 0 then row(run.saved and "REPLAY SAVED" or "SAVE REPLAY", { "save" }, not run.saved) end
    if hasStats then row("RUN STATS", { "runStats" }, true) end
    if how == "on" then row("STOP RECORDING", { "stop" }, true, ui.RED, ui.RED_HOVER) end
    ui.label(screen, left, y + HEIGHT - 62, inner, 30, 14, ui.DIM, "Replays can be watched in the lobby. Esc closes this.", "text", true)
end

local function draw()
    local screen = ui.screen("menu")
    local width, height = ui.size()
    local x, y = (width - WIDTH) / 2, (height - HEIGHT) / 2
    local left, inner = x + PAD, WIDTH - 2 * PAD
    local buttons = {}
    local function button(...) buttons[#buttons + 1] = ui.button(screen, ...) return buttons[#buttons] end
    ui.box(screen, ui.PANEL, x, y, WIDTH, HEIGHT)
    local function finish()
        ui.show(screen, LAYER)
        game.mouseTo(screen.widget)
        if options.waiting() then game.hearKeys() end
        open.buttons = buttons
    end
    if open.settings then
        options.draw{ screen = screen, button = button, left = left, y = y, inner = inner }
        return finish()
    end
    if open.actions.now then
        drawRun{ screen = screen, button = button, left = left, y = y, inner = inner }
        return finish()
    end

    local run = open.runId and currentRun()
    local runs = open.actions.runs()
    local rows = menu.rows(run and { run } or runs, open.actions.build)
    local count = run and #run.clips or #runs
    local pages = menu.pages(count)
    open.page = math.min(open.page, pages)
    local first = (open.page - 1) * PER_PAGE
    local top, bottom = y + 112, y + HEIGHT - 70

    if run then
        ui.label(screen, left, y + 20, inner - 380, 40, 24, ui.TEXT, rows[1].title)
        ui.label(screen, left, y + 62, inner - 380, 30, 15, ui.DIM, rows[1].detail, "text")
        local has = open.actions.hasStats(run)
        ui.enable(button(left + inner - 380, y + 26, 120, 46, 17, has and "Stats" or "No stats", { "stats" }), has)
        button(left + inner - 250, y + 26, 120, 46, 17, "Back", { "back" })
        button(left + inner - 120, y + 26, 120, 46, 17, "Delete", { "ask" }, ui.RED, ui.RED_HOVER)
    else
        local on = settings.get("record") == 1
        ui.label(screen, left, y + 26, 300, 44, 28, ui.TEXT, "Replays")
        button(left + inner - 440, y + 20, 280, 52, 19, on and "RECORDING: ON" or "RECORDING: OFF", { "record" },
            on and ui.GO or ui.OFF, on and ui.GO_HOVER or ui.HOVER)
        button(left + inner - 150, y + 20, 150, 52, 19, "Settings", { "settings" })
        ui.label(screen, left + inner - 440, y + 78, 440, 26, 14, on and ui.DIM or ui.WARN,
            on and "Every run is recorded, and kept if you save it." or "New runs are not recorded.", "text")
    end

    if open.asking and run then
        ui.label(screen, left, y + 300, inner, 50, 24, ui.TEXT, "Delete this replay?", "title", true)
        button(x + WIDTH / 2 - 210, y + 370, 200, 60, 20, "Delete it", { "delete" }, ui.RED, ui.RED_HOVER)
        button(x + WIDTH / 2 + 10, y + 370, 200, 60, 20, "Keep", { "keep" })
    elseif count == 0 then
        ui.label(screen, left, y + 320, inner, 50, 18, ui.DIM, settings.get("record") == 0
            and "No saved replays. Recording is off." or "No saved replays yet. Press " .. keys.label(settings.get("key")) .. " or Save Replay in the menu during a run.", "text", true)
    else
        local islands = run and menu.islandRows(run)
        for i = first + 1, math.min(first + PER_PAGE, count) do
            local rowY = top + (i - first - 1) * (ROW + GAP)
            if run then
                button(left, rowY, inner, ROW, 19, "", { "play", i })
                ui.label(screen, left + 18, rowY + 18, inner - 36, 30, 19, ui.TEXT, islands[i])
                local saved = menu.savedText(run.clips[i])
                if saved then
                    ui.box(screen, ui.SAVED, left, rowY, 6, ROW)
                    ui.label(screen, left + inner - 260, rowY + 20, 250, 28, 15, ui.SAVED, saved)
                end
            else
                button(left, rowY, inner, ROW, 19, "", { "open", rows[i].id })
                ui.label(screen, left + 18, rowY + 7, inner - 36, 28, 18, ui.TEXT, rows[i].title)
                ui.label(screen, left + 18, rowY + 35, inner - 36, 22, 13, ui.DIM, rows[i].detail, "text")
            end
        end
        if pages > 1 then
            ui.enable(button(left, bottom, 60, 44, 20, "<", { "page", -1 }), open.page > 1)
            ui.label(screen, left + 70, bottom, 140, 44, 16, ui.DIM, string.format("Page %d of %d", open.page, pages), "text", true)
            ui.enable(button(left + 220, bottom, 60, 44, 20, ">", { "page", 1 }), open.page < pages)
        end
    end
    local hint = run and not open.asking and "Click an island to watch from there. Esc closes this." or "Esc closes this."
    ui.label(screen, left + 300, bottom + 8, inner - 300, 30, 14, ui.DIM, hint, "text", true)

    finish()
end

local actions = {}
function actions.open(id) open.runId, open.runPage, open.page = id, open.page, 1 draw() end
function actions.back()
    if open.settings then
        open.settings = false
        options.cancel()
    else
        open.runId, open.asking, open.page = nil, false, open.runPage
    end
    draw()
end
function actions.settings() open.settings = true draw() end
function actions.record()
    settings.set("record", 1 - settings.get("record"))
    open.actions.changed()
    draw()
end
for name, act in pairs(options.actions) do
    actions[name] = function(what)
        if act(what) then open.actions.changed() end
        draw()
    end
end
function actions.ask() open.asking = true draw() end
function actions.keep() open.asking = false draw() end
function actions.page(step) open.page = open.page + step draw() end
function actions.delete()
    open.actions.delete(open.runId)
    actions.back()
end
function actions.play(index)
    local run, play = currentRun(), open.actions.play
    menu.close()
    play(run, index)
end

function actions.save() open.actions.save() draw() end
function actions.stop() open.actions.stop() draw() end
function actions.runStats() open.actions.stats() end
function actions.stats() open.actions.stats(currentRun()) end

-- what = { runs() -> the saved runs, delete(id), play(run, index), hasStats(run), stats(run), changed() after a setting was changed, build = the game's version }
-- During a run instead: { now() -> the run or nil, how it is recorded (see menu.now), whether it has stats; save(), stop(),
-- stats(), changed() }
function menu.open(what)
    if open or game.menuOpen() then return end
    open = { actions = what, page = 1, runPage = 1, controller = game.controller():GetAddress() }
    draw()
end

function menu.isOpen() return open ~= nil end

-- Makes room for another screen that keeps the mouse, and comes back.
function menu.suspend()
    open.away = true
    ui.hide("menu")
end
function menu.resume()
    if not open then return end
    open.away = false
    draw()
end

function menu.close()
    if not open then return end
    open = nil
    options.cancel()
    ui.hide("menu")
    game.ignoreKeys(false)
    game.mouseTo(nil)
end

-- Is the screen still there? A change of map takes it away.
local function alive()
    if not open then return false end
    local pc = game.controller()
    if pc and pc:GetAddress() == open.controller then return not open.away end
    open = nil
    options.cancel()
    return false
end

-- Waits for the key that a control shall get; call every frame.
function menu.listen()
    if not options.waiting() or not alive() then return end
    local result = options.listen()
    if result == "changed" then open.actions.changed() end
    if result then draw() end
end

-- Is a key being chosen for a control? Then pressing it does nothing else.
function menu.choosingKey() return options.busy() end

-- Esc keeps the old key. Returns whether one was being chosen.
function menu.keepKey()
    if not options.cancel() then return false end
    if open then draw() end
    return true
end

-- Lights up the button under the mouse; call a few times a second.
function menu.hover() if alive() then ui.hit(open.buttons) end end

function menu.click()
    local b = alive() and ui.hit(open.buttons)
    if b then return actions[b.action[1]](b.action[2]) end
    if open then menu.keepKey() end -- (a click next to everything)
end

return menu
