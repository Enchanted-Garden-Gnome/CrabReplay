--[[
    The run timeline: every island is a column from left to right, with the portal and the items picked, and graphs
    of health, shields, kills and crystals. A playhead marks a moment; the inventory below shows what was owned then.

    Two screens: the timeline itself, drawn anew when it scrolls, and the part below it, drawn anew when the
    playhead moves.
--]]
local game = require("game")
local ui = require("ui")
local stats = require("stats")
local symbols = require("symbols")
local playback = require("playback")
local T = {}

local NARROW, WIDE, PER_SECOND = 250, 520, 1.2 -- the width of a column
local STEP = 4                                 -- the finest detail of the graphs, in layout units
local MARGIN, PAD, LABELS = 40, 24, 116
local LAYER = 1200                             -- above the game's menus
-- where the rows are, from the top of the columns, and how high
local HEAD, PORTAL, ITEMS, HEALTH, SHIELDS, KILLS, CRYSTALS, BOTTOM = 36, 46, 146, 292, 378, 448, 524, 594
local ITEM_H, MAX_ITEMS, MAX_PASSED = 28, 5, 3
local HEALTH_H, SHIELDS_H, KILLS_H, CRYSTALS_H = 76, 46, 46, 44
local TOP = 112                                -- from the top of the window to the columns
local INFO_H, STATS_H, INVENTORY_H = 52, 62, 232

-- ---------------------------------------------------------------- arithmetic

-- Where each island is: { { x, w, length }, ... }, x from the start of the run.
function T.columns(run)
    local list, x = {}, 0
    for i, is in ipairs(run.islands) do
        local w = math.floor(math.max(NARROW, math.min(WIDE, NARROW + is.length * PER_SECOND)))
        list[i] = { x = x, w = w, length = is.length }
        x = x + w
    end
    return list
end

local function width(cols) return cols[#cols].x + cols[#cols].w end

-- The island and the time at this place.
function T.momentAt(cols, x)
    x = math.max(0, math.min(x, width(cols)))
    for i, c in ipairs(cols) do
        if x < c.x + c.w or i == #cols then return i, (x - c.x) / c.w * c.length end
    end
end

function T.placeOf(cols, i, t)
    local c = cols[i]
    return c.x + (c.length > 0 and math.min(1, t / c.length) or 0) * c.w
end

-- The island (its place in the list) and the time of { island = its number, at = seconds }; nil if it is not there.
function T.savedIn(run, moment)
    for i, is in ipairs(moment and run.islands or {}) do
        if is.island == moment.island then return i, math.min(moment.at, is.length) end
    end
end

function T.scroll(x, all, view) return math.max(0, math.min(x, all - view)) end

local function level(v) return v.health + v.armor end

-- Health and shields as steps { x, w, health, max, plates, front, cap } for drawing. A short dip is never lost.
function T.steps(course, length, w, step)
    local list, n = {}, 0
    if #course == 0 or length <= 0 then
        if #course > 0 then list[1] = setmetatable({ x = 0, w = w }, { __index = course[#course] }) end
        return list
    end
    for x = 0, w - 0.001, step do
        local from, to = x / w * length + 1e-6, math.min(w, x + step) / w * length
        while course[n + 1] and course[n + 1].t <= from do n = n + 1 end
        local v = course[n]
        local k = n + 1
        while course[k] and course[k].t < to do
            if not v or level(course[k]) < level(v) then v = course[k] end
            k = k + 1
        end
        if v then
            local last, right = list[#list], math.min(w, x + step)
            if last and last.health == v.health and last.max == v.max and last.plates == v.plates and last.front == v.front and last.cap == v.cap then
                last.w = right - last.x
            else
                list[#list + 1] = { x = x, w = right - x, health = v.health, max = v.max, plates = v.plates, front = v.front, cap = v.cap }
            end
        end
    end
    return list
end

-- One value of these notes as steps { x, w, value } for drawing, each with what was true at its end: the last one is
-- how the island ended.
function T.line(notes, name, length, w, step)
    if #notes == 0 then return {} end
    if length <= 0 then return { { x = 0, w = w, value = notes[#notes][name] } } end
    local list, n = {}, 1
    for x = 0, w - 0.001, step do
        local right = math.min(w, x + step)
        while notes[n + 1] and notes[n + 1].t <= right / w * length + 1e-6 do n = n + 1 end
        local last, value = list[#list], notes[n][name]
        if last and last.value == value then last.w = right - last.x else list[#list + 1] = { x = x, w = right - x, value = value } end
    end
    return list
end

-- The part of a list that fits into `room` lines, and how many more there are (they need a line, too).
function T.fitting(list, room)
    if #list <= room then return list, 0 end
    return table.move(list, 1, room - 1, 1, {}), #list - room + 1
end

-- Puts things of these widths into rows: { { x, row }, ... }, number of rows.
function T.flow(widths, room, gap)
    local places, x, row = {}, 0, 1
    for i, w in ipairs(widths) do
        if x > 0 and x + w > room then x, row = 0, row + 1 end
        places[i] = { x = x, row = row }
        x = x + w + gap
    end
    return places, row
end

-- (UMG cannot tell a text's width before it is shown)
local TEXT_WIDTH = 0.82
local function textWidth(text, size) return #text * size * TEXT_WIDTH end

function T.short(text, w, size)
    if textWidth(text, size) <= w then return text end
    return text:sub(1, math.max(1, math.floor(w / (size * TEXT_WIDTH)) - 2)) .. ".."
end

-- ---------------------------------------------------------------- drawing

local open -- { run, title, cols, scroll, island, time, bag, more, list, ... }; nil while closed

local icons = {}
local function asset(path)
    local full = path .. "." .. (path:match("[^/]+$") or "")
    local found = StaticFindObject(full)
    if not game.valid(found) and not icons[full] then
        icons[full] = true -- (asked for once)
        pcall(LoadAsset, path)
        found = StaticFindObject(full)
    end
    return game.valid(found) and found or nil
end
local function icon(def)
    local da = asset(def.path)
    return da and da.Icon or nil
end

-- The mod's own pictures are read anew for every drawing: the engine throws away what no screen shows any more.
local pictures = {}
local SYMBOLS = (debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/"):match("^(.*)/Scripts/") or "") .. "/Symbols/"
local function picture(symbol)
    if symbol.path then return asset(symbol.path) end
    if pictures[symbol.file] == nil then
        local ok, texture = pcall(function()
            return StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(game.controller(), SYMBOLS .. symbol.file .. ".png")
        end)
        pictures[symbol.file] = ok and game.valid(texture) and texture or false
    end
    return pictures[symbol.file] or nil
end

local function place(is) return (is.map or ""):match("^[^_]+") or "" end
local BIOME = { Tropical = ui.hex("2b5a4a"), Arctic = ui.hex("2f5078"), Volcanic = ui.hex("6b3a34") }
local HEALTH_FILL, HEALTH_LINE, PLATE, FRONT = ui.hex("24483a"), ui.hex("6fcf97"), ui.hex("4f78bd"), ui.hex("a9c5f7")
local KILLS_FILL, KILLS_LINE, CRYSTALS_FILL, CRYSTALS_LINE = ui.hex("4a2723"), ui.hex("e5786d"), ui.hex("33294f"), ui.hex("9b7ae6")
local SAVED_TAG, SAVED_HOVER, SAVED_W = ui.hex("a8326c"), ui.hex("cc4688"), 140
local SELECTED, LINE, DARK = ui.hex("1f2635"), ui.hex("2a3142"), ui.hex("12151c")

local function panelHeight()
    return TOP + BOTTOM + INFO_H + (open.more and STATS_H or 0) + ((open.bag or open.list) and INVENTORY_H or 0) + 12
end

-- left, top and width of the window, and left and width of the columns in it
local function frame()
    local w, h = ui.size()
    local W = math.min(w - 2 * MARGIN, 1840)
    local x, y = (w - W) / 2, math.max(8, (h - (TOP + BOTTOM + INFO_H + STATS_H + INVENTORY_H + 12)) / 2)
    return x, y, W, x + PAD + LABELS, W - 2 * PAD - LABELS
end

local function levelText(n) return n and n > 1 and "  " .. n or "" end

local function drawIsland(screen, button, i, left, top, view)
    local run, c, is = open.run, open.cols[i], open.run.islands[i]
    local x = left + c.x - open.scroll
    -- (a column at the edge is cut off: nothing may stick out)
    local from, to = math.max(x, left), math.min(x + c.w, left + view)
    if to - from < 4 then return end
    local function box(color, bx, by, bw, bh)
        local a, b = math.max(bx, left), math.min(bx + bw, left + view)
        if b - a >= 0.5 and bh >= 0.5 then ui.box(screen, color, a, by, b - a, bh) end
    end
    local inner, innerW = math.max(x + 10, left + 6), 0
    innerW = math.min(x + c.w - 10, left + view - 4) - inner
    local wide = innerW > 60
    local function label(lx, ly, lw, h, size, color, text, font, centre)
        if lw > 40 then ui.label(screen, lx, ly, lw, h, size, color, T.short(text, lw, size), font, centre) end
    end

    if i == open.island then box(SELECTED, x, top, c.w, BOTTOM) end
    box(BIOME[place(is)] or ui.BUTTON, x + 1, top, c.w - 2, HEAD)
    -- Symbols in a row, then the words; a symbol without a picture is a word, too. dim: 0 to 1
    local function row(p, rx, ry, rw, size, font, color, dim)
        local words, at = {}, rx
        for _, s in ipairs(p.icons) do
            local texture = picture(s)
            if not texture then
                if not s.named then words[#words + 1] = s.name end
            elseif at + size <= rx + rw then
                ui.image(screen, texture, at, ry, size, size, { R = s.tint.R, G = s.tint.G, B = s.tint.B, A = dim })
                at = at + size + 6
            end
        end
        if p.text ~= "" then words[#words + 1] = p.text end
        if #words > 0 then label(at + 2, ry + size / 2 - font + 1, rx + rw - at - 2, 22, font, color, table.concat(words, ", "), "text") end
    end
    if wide then
        local symbol, number = symbols.island(is.type), tostring(is.island)
        label(inner, top + 7, innerW, 26, 15, ui.TEXT, number)
        if innerW > 90 then
            local sx = inner + 14 + 13 * #number
            if symbol then box(DARK, sx - 4, top + 2, 32, 32) end -- (the symbol's colour can be close to the island's)
            row(symbol and { icons = { symbol }, text = "" } or { icons = {}, text = is.type }, sx, top + 6, inner + innerW - sx, 24, 13, ui.TEXT, 1)
        end
    end
    if i > 1 then box(LINE, x - 1, top + HEAD, 2, BOTTOM - HEAD) end

    -- the portal: the one taken stands out, with a line leading to it from the island before
    local came = is.came or (is.island == 1 and "Start of the run" or "Continued")
    if is.came and x >= left + 16 then box(ui.FILL, x - 16, top + PORTAL + 13, 26, 4) end
    if wide then
        box(is.came and ui.FILL or ui.BUTTON, inner, top + PORTAL, innerW, 30)
        if is.came then box(DARK, inner + 2, top + PORTAL + 2, innerW - 4, 26) end
        row(symbols.portal(came), inner + 8, top + PORTAL + 3, innerW - 14, 24, 13, ui.TEXT, 1)
        for n, p in ipairs(is.passed) do
            if n <= MAX_PASSED then row(symbols.portal(p), inner + 8, top + PORTAL + 12 + n * 22, innerW - 14, 20, 11, ui.DIM, 0.8) end
        end

        local shown, more = T.fitting(run:picks(i), MAX_ITEMS)
        for n, p in ipairs(shown) do
            local y = top + ITEMS + (n - 1) * ITEM_H
            if p.lost then
                label(inner + 8, y + 5, innerW - 12, 20, 12, ui.WARN, "Dropped " .. p.def.name, "text")
            else
                box(ui.BUTTON, inner, y, innerW, ITEM_H - 4)
                ui.image(screen, icon(p.def), inner + 3, y + 1, 24, 24)
                label(inner + 34, y + 4, innerW - 38, 20, 12, ui.TEXT, p.def.name .. levelText(p.level), "text")
            end
        end
        if more > 0 then button(inner, top + ITEMS + (MAX_ITEMS - 1) * ITEM_H, innerW, ITEM_H - 4, 12, "+" .. more .. " more", { "all", i }) end
    end

    local course = run:course(i)
    local base, sbase = top + HEALTH + HEALTH_H, top + SHIELDS + SHIELDS_H
    local steps = T.steps(course, c.length, c.w, STEP)
    for _, s in ipairs(steps) do
        local h = HEALTH_H * math.max(0, math.min(1, s.health / open.maxHealth))
        box(HEALTH_FILL, x + s.x, base - h, s.w, h)
        box(HEALTH_LINE, x + s.x, base - h, s.w, 3)
        box(ui.DIM, x + s.x, base - HEALTH_H * math.min(1, s.max / open.maxHealth), s.w, 1)
        local y = sbase
        for n = 1, s.plates do -- the front plate, which is the one being hit, on top
            local ph = SHIELDS_H * (n == s.plates and s.front or s.cap) / open.maxArmor
            y = y - ph
            box(n == s.plates and FRONT or PLATE, x + s.x, y, s.w, math.max(1, ph - 2))
        end
    end
    box(ui.BUTTON, x, sbase, c.w, 1)

    local counts = run:counts(i)
    local kbase, cbase = top + KILLS + KILLS_H, top + CRYSTALS + CRYSTALS_H
    local function graph(name, bottom, height, most, fill, line)
        for _, s in ipairs(T.line(counts, name, c.length, c.w, STEP)) do
            local h = height * math.max(0, math.min(1, s.value / most))
            box(fill, x + s.x, bottom - h, s.w, h)
            box(line, x + s.x, bottom - math.max(h, 3), s.w, 3)
        end
        box(ui.BUTTON, x, bottom, c.w, 1)
        if #counts == 0 and wide then label(inner, bottom - height / 2 - 9, innerW, 20, 11, ui.DIM, "no graph in older runs", "text") end
    end
    graph("kills", kbase, KILLS_H, open.maxKills, KILLS_FILL, KILLS_LINE)
    graph("crystals", cbase, CRYSTALS_H, open.maxCrystals, CRYSTALS_FILL, CRYSTALS_LINE)
    if wide then
        local first, last = course[1], course[#course]
        if last then
            local beside = 0 -- (a low line would run through the numbers: then they stand above it)
            for _, s in ipairs(steps) do if s.x < 130 + inner - x and s.x + s.w > inner - x then beside = math.max(beside, HEALTH_H * s.health / open.maxHealth) end end
            label(inner, base - 20 - (beside < 26 and beside + 2 or 0), innerW, 20, 12, ui.TEXT, string.format("%s / %s", stats.number(math.ceil(last.health)), stats.number(last.max)), "text")
            local text = "none"
            if first.armor > 0 or last.armor > 0 then
                text = string.format("%s to %s", stats.number(math.ceil(first.armor)), stats.number(math.ceil(last.armor)))
                if last.plates > 0 then text = text .. ", " .. last.plates .. (last.plates == 1 and " plate" or " plates") end
            end
            label(inner, sbase + 3, innerW, 20, 11, ui.DIM, text, "text")
        end
        label(inner, kbase + 1, 90, 26, 16, ui.TEXT, stats.number(open.kills[i]))
        label(inner + 90, kbase + 5, innerW - 90, 20, 11, ui.DIM, stats.number(open.killsSoFar[i]) .. " so far", "text")
        label(inner, cbase + 3, innerW, 20, 12, ui.TEXT, stats.number(run:crystals(i)), "text")
    end
end

local drawDetails

local function draw()
    local screen = ui.screen("stats")
    local x, y, W, left, view = frame()
    pictures = {}
    local buttons = {}
    local function button(...) buttons[#buttons + 1] = ui.button(screen, ...) return buttons[#buttons] end
    ui.box(screen, ui.PANEL, x, y, W, panelHeight())
    ui.label(screen, x + PAD, y + 14, 220, 40, 24, ui.TEXT, "Run stats")
    ui.label(screen, x + PAD + 230, y + 24, W - 720, 26, 14, ui.DIM, open.title or "", "text")
    button(x + W - PAD - 120, y + 14, 120, 42, 16, "Back", { "close" })

    local all = width(open.cols)
    open.scroll = T.scroll(open.scroll, all, view)

    -- the whole run in small, with the part shown below marked
    local sx, sy = left, y + 68
    local shownW = math.min(view, view * view / all)
    ui.box(screen, ui.TEXT, sx + open.scroll / all * view - 2, sy - 3, shownW + 4, 30)
    for i, c in ipairs(open.cols) do
        local cw = c.w / all * view
        ui.box(screen, BIOME[place(open.run.islands[i])] or ui.BUTTON, sx + c.x / all * view + 0.5, sy, math.max(1, cw - 1), 24)
        if cw > 26 then ui.label(screen, sx + c.x / all * view, sy + 2, cw, 20, 11, ui.TEXT, tostring(open.run.islands[i].island), "text", true) end
    end
    open.strip = { x = sx, y = sy - 3, w = view, h = 30 }
    if all > view then
        ui.enable(button(x + PAD, sy - 3, 44, 30, 14, "<", { "scroll", -1 }), open.scroll > 0)
        ui.enable(button(x + PAD + 50, sy - 3, 44, 30, 14, ">", { "scroll", 1 }), open.scroll < all - view)
    end

    local top = y + TOP
    local savedX = open.savedIsland and T.placeOf(open.cols, open.savedIsland, open.savedTime)
    if savedX then ui.box(screen, ui.SAVED, sx + savedX / all * view - 2, sy - 6, 4, 36) end
    for _, r in ipairs{ { HEAD - 29, "Island" }, { PORTAL + 4, "Portal" }, { ITEMS + 2, "Items" }, { HEALTH + 4, "Health", HEALTH_LINE },
        { SHIELDS + 4, "Shields", FRONT }, { KILLS + 4, "Kills", KILLS_LINE },
        { CRYSTALS + 4, "Crystals", CRYSTALS_LINE } } do
        ui.label(screen, x + PAD, top + r[1], LABELS, 26, 15, r[3] or ui.TEXT, r[2])
    end
    for i in ipairs(open.cols) do drawIsland(screen, button, i, left, top, view) end
    -- the moment at which the run was saved: a line through its column, and a button to go there
    local mark = savedX and savedX - open.scroll
    if mark and mark >= 0 and mark <= view then
        ui.box(screen, ui.SAVED, left + math.min(mark, view - 3), top + HEAD, 3, BOTTOM - HEAD)
        -- (in the island's header, right of its number and symbol)
        local c = open.cols[open.savedIsland]
        local from = math.max(c.x - open.scroll, 0) + 100
        local to = math.min(c.x - open.scroll + c.w, view) - SAVED_W - 6
        button(left + math.max(0, math.min(math.max(mark - SAVED_W / 2, from), to)), top + 6, SAVED_W, 24, 11,
            "Saved at " .. playback.clock(open.savedTime), { "saved" }, SAVED_TAG, SAVED_HOVER)
    end
    open.area = { x = left, y = top, w = view, h = BOTTOM }
    open.head = ui.box(screen, ui.TEXT, left, top + HEAD, 3, BOTTOM - HEAD)
    ui.show(screen, LAYER)
    pictures = {}
    open.buttons = buttons
    drawDetails()
end

local GROUPS = { { "Weapon mods", "WeaponMod", 1 }, { "Ability mods", "AbilityMod", 2 }, { "Melee mods", "MeleeMod", 3 }, { "Perks", "Perk", 4 }, { "Relics", "Relic" } }

-- The things in a row of the inventory: { def, text, amount, new }
local function chipsOf(inv, kind)
    local chips = {}
    for _, o in ipairs(inv.items) do
        if o.def.kind == kind then
            chips[#chips + 1] = { def = o.def, text = o.def.name .. levelText(o.level), amount = o.total ~= 0 and "+" .. stats.amount(o.def, o.total) or "",
                enh = o.enh, new = o.new }
        end
    end
    return chips
end

-- Draws rows of items: groups = { { title, chips }, ... }. When there are too many, they get smaller and lose the
-- icon, which only shows an item's category; the name always stays.
local LARGE = { size = 11, icon = 30, row = 32, gap = 6 }
local SMALL = { size = 9, icon = 4, row = 24, gap = 4 }
local function drawChips(screen, groups, x, y, w, room)
    local TITLE = 170
    local function layout(style)
        local all, rows = {}, 0
        for g, group in ipairs(groups) do
            local widths = {}
            for n, c in ipairs(group[2]) do
                c.extra = (c.amount ~= "" and "  " .. c.amount or "") .. (style == LARGE and c.enh ~= "" and "  " .. c.enh or "")
                widths[n] = style.icon + 4 + textWidth(c.text .. c.extra, style.size) + 4
            end
            local places, count = T.flow(widths, w - TITLE, style.gap)
            all[g] = { places = places, widths = widths, from = rows }
            if style == LARGE or #widths > 0 then rows = rows + count end
        end
        return all, rows
    end
    local style = LARGE
    local all, rows = layout(style)
    if rows * style.row > room then
        style = SMALL
        all, rows = layout(style)
    end
    local step = math.min(style.row, room / rows)
    local textY = (step - 4) / 2 - style.size
    for g, group in ipairs(groups) do
        local l, chips = all[g], group[2]
        if style == LARGE or #chips > 0 then
            ui.label(screen, x, y + l.from * step + textY, TITLE - 5, 22, style.size + 1, ui.DIM, group[1], "text")
            if #chips == 0 then ui.label(screen, x + TITLE, y + l.from * step + textY, 100, 22, style.size + 1, ui.DIM, "none", "text") end
        end
        for n, c in ipairs(chips) do
            local cx, cy, cw = x + TITLE + l.places[n].x, y + (l.from + l.places[n].row - 1) * step, l.widths[n]
            if c.new then ui.box(screen, ui.FILL, cx - 2, cy - 2, cw + 4, step) end
            ui.box(screen, ui.BUTTON, cx, cy, cw, step - 4)
            if style == LARGE then ui.image(screen, icon(c.def), cx + 2, cy + 2, step - 8, step - 8) end
            local nameW = textWidth(c.text, style.size)
            ui.label(screen, cx + style.icon, cy + textY, nameW, 20, style.size, ui.TEXT, c.text, "text")
            if c.extra ~= "" then ui.label(screen, cx + style.icon + nameW, cy + textY, textWidth(c.extra, style.size), 20, style.size, ui.FILL, c.extra, "text") end
        end
    end
end

function drawDetails()
    local screen = ui.screen("details")
    local x, y, W, left, view = frame()
    local run, i, t = open.run, open.island, open.time
    local is = run.islands[i]
    local buttons = {}
    local function button(...) buttons[#buttons + 1] = ui.button(screen, ...) return buttons[#buttons] end
    local at = T.placeOf(open.cols, i, t) - open.scroll
    ui.move(open.head, at >= 0 and at <= view and left + math.min(at, view - 3) or -100, y + TOP + HEAD)

    local top = y + TOP + BOTTOM + 8
    ui.box(screen, ui.BUTTON, x + PAD, top - 4, W - 2 * PAD, 1)
    local v = run:vitalsAt(i, t)
    local text = v and string.format("health %s   shields %s", stats.number(math.ceil(v.health)), stats.number(math.ceil(v.armor))) or ""
    if v and v.plates > 0 then text = text .. string.format(" (%d plate%s, front one %s)", v.plates, v.plates == 1 and "" or "s", stats.number(math.ceil(v.front))) end
    local n = run:countsAt(i, t)
    if n then text = text .. string.format("   kills %s   crystals %s", stats.number(n.kills), stats.number(n.crystals)) end
    ui.label(screen, x + PAD, top + 8, 330, 28, 16, ui.TEXT, string.format("Island %d at %s", is.island, playback.clock(t)))
    ui.label(screen, x + PAD + 340, top + 10, W - 1000, 26, 14, ui.DIM, text, "text")
    local bx = x + W - PAD
    bx = bx - 200 button(bx, top + 2, 200, 38, 14, open.bag and "Hide inventory" or "Show inventory", { "bag" })
    bx = bx - 160 button(bx, top + 2, 150, 38, 14, open.more and "Fewer stats" or "More stats", { "more" })
    if open.what.play and open.what.canPlay(is.island) then bx = bx - 210 button(bx, top + 2, 200, 38, 14, "Watch from here", { "watch" }, ui.GO, ui.GO_HOVER) end
    top = top + INFO_H

    if open.more then
        local c, grew, left_ = run:counters(i), {}, {}
        for n, g in ipairs(run:growth(i)) do grew[n] = g.def.name .. " +" .. stats.amount(g.def, g.gain) end
        for n, l in ipairs(is.left) do left_[n] = l.def.name end
        local cells = { { "Damage dealt", stats.number(c.dealt) }, { "Damage taken, armor included", stats.number(c.taken) }, { "Crystals", "+" .. stats.number(c.earned) .. "  -" .. stats.number(c.spent) },
            { "Time", playback.clock(is.length) }, { "Bought, rerolled, salvaged", string.format("%d, %d, %d", c.buys, c.rerolls, c.salvages) }, { "Totems", tostring(c.totems) } }
        local cw = { 150, 270, 190, 80, 260, 90 }
        local cx = x + PAD
        for n, cell in ipairs(cells) do
            ui.label(screen, cx, top, cw[n], 20, 10, ui.DIM, cell[1], "text")
            ui.label(screen, cx, top + 20, cw[n], 24, 13, ui.TEXT, cell[2], "text")
            cx = cx + cw[n]
        end
        local half = (x + W - PAD - cx) / 2
        for n, cell in ipairs{ { "Items that grew", table.concat(grew, ", ") }, { "Left behind", table.concat(left_, ", ") } } do
            ui.label(screen, cx + (n - 1) * half, top, half - 10, 20, 10, ui.DIM, cell[1], "text")
            ui.label(screen, cx + (n - 1) * half, top + 20, half - 10, 24, 12, ui.TEXT, T.short(cell[2] ~= "" and cell[2] or "none", half - 16, 12), "text")
        end
        top = top + STATS_H
    end

    if open.list then
        local chips = {}
        for n, p in ipairs(run:picks(open.list)) do chips[n] = { def = p.def, text = (p.lost and "Dropped " or "") .. p.def.name .. levelText(p.level), amount = "", enh = "" } end
        drawChips(screen, { { "Island " .. run.islands[open.list].island, chips } }, x + PAD, top, W - 2 * PAD, INVENTORY_H)
    elseif open.bag then
        local inv, groups, equipped = run:inventoryAt(i, t), {}, {}
        for n = 1, 3 do if inv.equip[n] then equipped[#equipped + 1] = { def = inv.equip[n], text = inv.equip[n].name, amount = "", enh = "" } end end
        groups[1] = { "Equipped", equipped }
        for n, g in ipairs(GROUPS) do
            local chips = chipsOf(inv, g[2])
            groups[n + 1] = { g[1] .. (g[3] and inv.slots[g[3]] and string.format(" %d/%d", #chips, inv.slots[g[3]]) or ""), chips }
        end
        drawChips(screen, groups, x + PAD, top, W - 2 * PAD, INVENTORY_H)
    end
    ui.show(screen, LAYER + 1)
    game.focus(screen.widget)
    open.detailButtons = buttons
end

-- ---------------------------------------------------------------- acting

local actions = {}
function actions.scroll(direction)
    -- (to the next column's edge)
    local _, _, _, _, view = frame()
    local x = open.scroll
    if direction > 0 then
        for _, c in ipairs(open.cols) do if c.x > open.scroll + 1 then x = c.x break end end
    else
        for _, c in ipairs(open.cols) do if c.x < open.scroll - 1 then x = c.x end end
    end
    open.scroll = T.scroll(x, width(open.cols), view)
    draw()
end
function actions.bag() open.bag, open.list = not open.bag, nil draw() end
function actions.more() open.more = not open.more draw() end
function actions.all(i) open.list, open.bag = open.list ~= i and i or nil, false draw() end
function actions.close() T.close() end
function actions.watch()
    local play, island, t = open.what.play, open.run.islands[open.island].island, open.time
    open = nil
    ui.hide("stats") ui.hide("details")
    play(island, t)
end

local function select(i, t)
    local other = i ~= open.island
    open.island, open.time = i, t
    if other then draw() else drawDetails() end -- (the island's column is lit up)
end

function actions.saved() select(open.savedIsland, open.savedTime) end

-- what = { run = the stats, title, saved = the moment the run was saved (see library.savedMoment) or nil, latest = start at the end of the run, play(island, seconds) and
-- canPlay(island) if it can be watched, onClose() }
function T.open(what)
    if open or #what.run.islands == 0 then return false end
    local run = what.run
    open = { what = what, run = run, title = what.title, cols = T.columns(run), scroll = 0, island = 1, time = 0, maxHealth = 1, maxArmor = 200,
        maxKills = 1, maxCrystals = 1,
        kills = {}, killsSoFar = {}, controller = game.controller():GetAddress() }
    open.savedIsland, open.savedTime = T.savedIn(run, what.saved)
    local sum = 0
    for i, is in ipairs(run.islands) do
        for _, v in ipairs(run:course(i)) do open.maxHealth, open.maxArmor = math.max(open.maxHealth, v.max), math.max(open.maxArmor, v.armor) end
        for _, n in ipairs(run:counts(i)) do open.maxKills, open.maxCrystals = math.max(open.maxKills, n.kills), math.max(open.maxCrystals, n.crystals) end
        open.kills[i] = run:counters(i).kills
        sum = sum + open.kills[i]
        open.killsSoFar[i] = sum
    end
    if what.latest then
        open.island = #run.islands
        open.time, open.scroll = run.islands[#run.islands].length, math.huge
    end
    draw()
    return true
end

function T.isOpen() return open ~= nil end

function T.close()
    if not open then return end
    local onClose = open.what.onClose
    open = nil
    ui.hide("stats") ui.hide("details")
    if onClose then onClose() end
end

-- Is the screen still there? A change of map takes it away.
local function alive()
    if not open then return false end
    local pc = game.controller()
    if pc and pc:GetAddress() == open.controller then return true end
    open = nil
    return false
end

function T.hover()
    if not alive() then return end
    ui.hit(open.buttons)
    ui.hit(open.detailButtons)
end

function T.click()
    if not alive() then return end
    local b = ui.hit(open.detailButtons) or ui.hit(open.buttons)
    if b then return actions[b.action[1]](b.action[2]) end
    local x, y = ui.mouse()
    if ui.inside(open.area, x, y) then
        select(T.momentAt(open.cols, x - open.area.x + open.scroll))
    elseif ui.inside(open.strip, x, y) then
        local all = width(open.cols)
        open.scroll = (x - open.strip.x) / open.strip.w * all - open.area.w / 2
        draw()
    end
end

return T
