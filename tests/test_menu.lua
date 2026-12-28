-- The texts of the replay menu. (menu.lua needs the game only when it is opened.)
local menu = require("menu")
local function eq(got, want) if got ~= want then error(string.format("got %s, want %s", tostring(got), tostring(want)), 2) end end

local function run(fields)
    local r = { id = 7, date = "2026-12-22 15:00", difficulty = "Gold", state = "finished", result = "win", build = "2470", clips = {} }
    for k, v in pairs(fields) do r[k] = v end
    return r
end
local clips = {}
for i = 1, 28 do clips[i] = { file = "x", island = i, type = "Arena", map = "Tropical_Arena_B", length = 90, size = 5000000 } end

local row = menu.rows({ run{ clips = clips } }, "2470")[1]
eq(row.id, 7)
eq(row.title, "2026-12-22 15:00  Gold  Win")
eq(row.detail, "28 islands  42:00  140 MB")
eq(menu.rows({ run{ result = "loss" } }, "2470")[1].title, "2026-12-22 15:00  Gold  Loss")
local function unfinished(state) local r = run{ state = state } r.result = nil return menu.rows({ r }, "2470")[1].title end
eq(unfinished("unfinished"), "2026-12-22 15:00  Gold  Unfinished")
eq(unfinished("finished"), "2026-12-22 15:00  Gold  Left") -- to the lobby, with no way to continue
eq(menu.rows({ run{ clips = { clips[1] }, build = "2469" } }, "2470")[1].detail, "1 island  1:30  5 MB  made with another game version")
eq(menu.rows({ run{ clips = { { island = 1, length = 5 } } } }, "2470")[1].detail, "1 island  0:05  0 MB") -- size not known

local islands = menu.islandRows(run{ clips = { { island = 5, type = "Arena", map = "Tropical_Arena_B", length = 95 },
    { island = 6, type = "Shop", map = "Arctic_Shop_A", length = 3725 } } })
eq(islands[1], "Island 5  Tropical  Arena  1:35")
eq(islands[2], "Island 6  Arctic  Shop  62:05")

-- where a run was saved in the middle of it
eq(menu.savedText({ island = 5, length = 95, saved = 32.7 }), "Saved here at 0:32") eq(menu.savedText({ island = 5, length = 95 }), nil)
eq(menu.rows({ run{ clips = { { island = 5, length = 95, saved = 32.7 } } } }, "2470")[1].detail, "1 island  1:35  0 MB  saved on island 5 at 0:32")

-- pages of 8
eq(menu.pages(0), 1) eq(menu.pages(8), 1) eq(menu.pages(9), 2) eq(menu.pages(28), 4)

-- the menu during a run
local function now(fields, how) return menu.now(fields and run(fields), how) end
eq(now({ clips = { clips[1], clips[2] }, saved = true }, "on").title, "Gold  2 islands  Replay saved")
eq(now({ clips = { clips[1] } }, "on").title, "Gold  1 island  Replay not saved")
eq(now({ clips = {} }, "on").title, "Gold  0 islands")
eq(now({ clips = {} }, "on").status, "This run is being recorded.")
eq(now({ clips = {} }, "stopped").status, "Recording is stopped for this run. The next run is recorded again.")
eq(now({ clips = {} }, "failed").status, "Recording failed for this run.")
eq(now(nil, "off").title, "") eq(now(nil, "off").status, "Recording is off. You can turn it on in the lobby.")
