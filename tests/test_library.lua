-- The library's rules: which recordings are kept and which are deleted, and when.
local L = require("library")

-- A Demos folder and a list file in memory.
local function fake(files, text)
    local disk = { files = files or {}, text = text, writable = true }
    disk.io = {
        read = function() return disk.text end,
        write = function(t) if not disk.writable then return false end disk.text = t return true end,
        remove = function(f) if disk.locked == f then return false end disk.files[f] = nil return true end,
        size = function(f) return disk.files[f] end,
        setAside = function() disk.aside, disk.text = disk.text, nil return true end,
        now = function() disk.clock = (disk.clock or 1000) + 1 return disk.clock end,
        date = function() return "2026-12-22 15:00" end,
    }
    return disk
end
local function start(disk) local lib = L.new(disk.io) lib:startup() return lib end
local function clip(lib, disk, island)
    local f = lib:beginClip{ island = island, type = "Arena", map = "Tropical_Arena_A" }
    disk.files[f] = 1000
    lib:endClip(60)
    return f
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end
local GOLD = { difficulty = "Gold", build = "1" }
local function continueAt(island, difficulty) return { difficulty = difficulty or "Gold", build = "1", island = island } end

local tests = {}

function tests.finished_unsaved_run_is_deleted_in_the_lobby()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1) lib:finish("loss")
    eq(count(d.files), 1)
    lib:lobby{ fromRun = true, canContinue = false }
    eq(count(d.files), 0) eq(#lib:saved(), 0) eq(lib:current(), nil)
end

function tests.saved_run_stays()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD)
    eq(lib:save(), "saved") eq(lib:save(), "already") -- before the first clip, i.e. between islands
    local f = clip(lib, d, 1)
    lib:finish("win") lib:lobby{ fromRun = true, canContinue = false }
    eq(#lib:saved(), 1) eq(lib:save(), nil)
    local run = start(d):saved()[1] -- read back from the list
    eq(run.result, "win") eq(run.state, "finished") eq(run.difficulty, "Gold") eq(run.date, "2026-12-22 15:00") eq(run.build, "1")
    local c = run.clips[1]
    eq(c.file, f) eq(c.island, 1) eq(c.type, "Arena") eq(c.map, "Tropical_Arena_A") eq(c.length, 60) eq(c.size, 1000)
    eq(f:sub(1, 11), "crabreplay_") eq(f:sub(-7), ".replay")
end

function tests.sizes_are_measured_again_later()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save()
    local f = clip(lib, d, 1)
    d.files[f] = 90000 -- the engine is still writing when the recording stops
    lib:lobby{ fromRun = true, canContinue = false }
    eq(lib:saved()[1].clips[1].size, 90000)
end

function tests.saving_on_the_end_screen_keeps_the_run()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1) lib:finish("loss")
    eq(lib:save(), "saved")
    lib:lobby{ fromRun = true, canContinue = false }
    eq(#lib:saved(), 1) eq(count(d.files), 1)
end

function tests.continuing_replaces_the_islands_played_again()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD)
    local old = {}
    for i = 1, 5 do old[i] = clip(lib, d, i) end
    lib:save() lib:lobby{ fromRun = true, canContinue = true }
    lib = start(d) lib:lobby{ fromRun = false, canContinue = true }
    local run = lib:continueRun(continueAt(4))
    eq(#run.clips, 3) eq(run.saved, true) eq(count(d.files), 3) eq(lib:current(), run)
    local new = clip(lib, d, 4)
    assert(new ~= old[4], "a re-recorded island needs a new file name")
    eq(#lib:saved(), 1) eq(#lib:saved()[1].clips, 4)
end

function tests.continuing_before_the_lobby_has_settled_still_finds_the_run()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) for i = 1, 4 do clip(lib, d, i) end
    eq(#lib:continueRun(continueAt(4)).clips, 3)
end

function tests.crash_keeps_unsaved_unfinished_run()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) for i = 1, 4 do clip(lib, d, i) end
    lib = start(d)
    eq(count(d.files), 4) eq(#lib:saved(), 0) eq(lib:current(), nil)
    eq(#lib:continueRun(continueAt(4)).clips, 3)
end

function tests.crash_drops_clip_without_length()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() clip(lib, d, 1)
    local f = lib:beginClip{ island = 2, type = "Shop", map = "Tropical_Shop_A" }
    d.files[f] = 500
    lib = start(d)
    eq(#lib:saved()[1].clips, 1) eq(d.files[f], nil)
end

function tests.quit_on_end_screen_deleted_at_startup()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1) lib:finish("loss")
    start(d)
    eq(count(d.files), 0)
end

function tests.left_without_continue_deleted()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1) lib:lobby{ fromRun = true, canContinue = false }
    eq(count(d.files), 0)
    lib:newRun(GOLD) clip(lib, d, 1) lib:save() lib:lobby{ fromRun = true, canContinue = false }
    eq(lib:saved()[1].state, "finished")
end

function tests.new_run_deletes_unfinished_unsaved_only()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1) lib:save() lib:lobby{ fromRun = true, canContinue = true }
    lib:newRun(GOLD) clip(lib, d, 1) lib:lobby{ fromRun = true, canContinue = true }
    eq(count(d.files), 2)
    lib:newRun(GOLD)
    eq(count(d.files), 1) eq(#lib:saved(), 1)
end

function tests.continue_with_no_match_starts_new()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1) lib:lobby{ fromRun = true, canContinue = true }
    local run = lib:continueRun(continueAt(8)) -- the run on record never got near island 8
    eq(#run.clips, 0) eq(run.saved, false) eq(count(d.files), 0) eq(lib:current(), run)
end

function tests.continue_other_difficulty_starts_new()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) for i = 1, 4 do clip(lib, d, i) end
    lib:lobby{ fromRun = true, canContinue = true }
    eq(#lib:continueRun(continueAt(4, "Ruby")).clips, 0)
end

function tests.missing_file_drops_clip()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save()
    local gone = clip(lib, d, 1) clip(lib, d, 2) lib:finish("win") lib:lobby{ fromRun = true, canContinue = false }
    d.files[gone] = nil
    lib = start(d)
    eq(#lib:saved()[1].clips, 1) eq(lib:saved()[1].clips[1].island, 2)
end

function tests.saved_run_without_clips_is_removed_in_lobby()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() lib:lobby{ fromRun = true, canContinue = false }
    eq(#lib:saved(), 0)
end

function tests.a_file_that_could_not_be_deleted_is_deleted_at_the_next_start()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) local f = clip(lib, d, 1)
    d.locked = f
    lib:finish("loss") lib:lobby{ fromRun = true, canContinue = false }
    eq(count(d.files), 1)
    d.io.now = function() return 5 end
    lib = start(d) eq(count(d.files), 1) -- still locked
    lib:newRun(GOLD) assert(lib:beginClip{ island = 1, type = "Arena", map = "M" } ~= f, "a name still to be deleted is not used again")
    d.locked = nil
    start(d) eq(count(d.files), 0)
end

function tests.damaged_list_text_gives_empty_library_and_deletes_no_file()
    local good = fake() local lib = start(good)
    lib:newRun(GOLD) lib:save() clip(lib, good, 1) clip(lib, good, 2)
    for _, text in ipairs{ "", "garbage", good.text:sub(1, #good.text // 2), (good.text:gsub("^[^\n]+", "crabreplay=99")) } do
        local d = fake({}, text)
        for f in pairs(good.files) do d.files[f] = 5 end
        d.io.now = function() return 2000 end
        lib = start(d)
        eq(#lib:saved(), 0) eq(count(d.files), 2)
        lib:newRun(GOLD) lib:save()
        local f = lib:beginClip{ island = 1, type = "Arena", map = "M" }
        eq(d.files[f], nil) -- a new recording never takes the name of a file already there
        d.files[f] = 5 lib:endClip(9)
        start(d)
        eq(count(d.files), 3)
    end
end

function tests.numbers_go_up_even_if_the_clock_goes_back()
    local d = fake() local lib = start(d)
    local first = lib:newRun(GOLD).id
    d.io.now = function() return 5 end
    lib:save() clip(lib, d, 1)
    assert(start(d):newRun(GOLD).id > first, "ids must go up")
end

function tests.delete_removes_the_run_and_its_files()
    local d = fake() local lib = start(d)
    for _ = 1, 2 do
        lib:newRun(GOLD) lib:save() clip(lib, d, 1) lib:finish("win") lib:lobby{ fromRun = true, canContinue = false }
    end
    local newest, oldest = lib:saved()[1], lib:saved()[2]
    assert(newest.id > oldest.id, "newest first")
    lib:delete(newest.id)
    eq(#lib:saved(), 1) eq(lib:saved()[1], oldest) eq(count(d.files), 1) eq(#start(d):saved(), 1)
end

function tests.dropped_clip_leaves_nothing()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD)
    d.files[lib:beginClip{ island = 1, type = "Arena", map = "M" }] = 5
    lib:dropClip()
    eq(count(d.files), 0) eq(#lib:current().clips, 0)
    lib:dropClip() lib:endClip(5) -- nothing open: no effect
end

function tests.the_map_can_come_after_the_recording_started()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save()
    d.files[lib:beginClip{ island = 1, type = "Arena" }] = 5
    lib:setMap("Tropical_Arena_A") lib:endClip(9)
    eq(start(d):saved()[1].clips[1].map, "Tropical_Arena_A")
    lib:setMap("Other") -- nothing open: no effect
    eq(lib:current().clips[1].map, "Tropical_Arena_A")
end

function tests.a_clip_without_a_map_is_dropped() -- it could not be played
    local d = fake() local lib = start(d)
    lib:newRun(GOLD)
    d.files[lib:beginClip{ island = 1, type = "Arena" }] = 5
    lib:endClip(9)
    eq(count(d.files), 0) eq(#lib:current().clips, 0)
end

function tests.no_clip_when_the_list_cannot_be_written()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) d.writable = false
    eq(lib:beginClip{ island = 1, type = "Arena", map = "M" }, nil) eq(#lib:current().clips, 0)
end

function tests.saving_says_so_when_the_list_cannot_be_written()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) d.writable = false
    eq(lib:save(), "failed") eq(lib:current().saved, false)
    d.writable = true
    eq(lib:save(), "saved")
end

function tests.leaving_after_a_win_notes_the_win()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() clip(lib, d, 28) lib:lobby{ fromRun = true, canContinue = true, won = true }
    eq(lib:saved()[1].result, "win") eq(lib:saved()[1].state, "unfinished")
end

-- An older saved run must never lose islands to a run it has nothing to do with.
function tests.a_newer_run_ends_older_saved_runs()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() for i = 1, 6 do clip(lib, d, i) end
    lib = start(d) -- quit for good
    lib:newRun(GOLD) -- (this one records nothing)
    lib:lobby{ fromRun = true, canContinue = true }
    local run = lib:continueRun(continueAt(4))
    eq(#run.clips, 0) eq(count(d.files), 6) eq(#lib:saved()[1].clips, 6)
end

function tests.a_run_that_is_not_recorded_ends_older_ones()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() for i = 1, 6 do clip(lib, d, i) end lib:lobby{ fromRun = true, canContinue = true }
    lib:newRun(GOLD) clip(lib, d, 1) lib:lobby{ fromRun = true, canContinue = true }
    lib:otherRun() -- e.g. with friends
    eq(count(d.files), 6) -- the unsaved one is over, too
    eq(#lib:continueRun(continueAt(4)).clips, 0) eq(count(d.files), 6)
end

function tests.a_continued_run_can_be_continued_again()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() for i = 1, 5 do clip(lib, d, i) end lib:lobby{ fromRun = true, canContinue = true }
    lib:continueRun(continueAt(4)) clip(lib, d, 4) lib:lobby{ fromRun = true, canContinue = true }
    eq(#lib:continueRun(continueAt(4)).clips, 3) eq(#lib:saved(), 1)
end

function tests.a_list_that_cannot_be_opened_is_not_written_over()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() clip(lib, d, 1) lib:finish("win") lib:lobby{ fromRun = true, canContinue = false }
    local text, read = d.text, d.io.read
    d.io.read = function() return nil, "locked" end
    lib = start(d) lib:lobby{ fromRun = false, canContinue = false }
    eq(d.text, text)
    d.io.read = read -- readable again: it is read before anything is written
    lib:newRun(GOLD) eq(#lib:saved(), 1) eq(#lib:saved()[1].clips, 1)
end

function tests.a_damaged_list_is_set_aside_before_writing_a_new_one()
    local d = fake({}, "garbage")
    local lib = start(d) lib:newRun(GOLD)
    eq(d.aside, "garbage")
end

function tests.startup_never_deletes_a_file_it_cannot_open()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) lib:save() local f = clip(lib, d, 1) clip(lib, d, 2) lib:finish("win")
    local size = d.io.size
    d.io.size = function(x) if x == f then return nil, "locked" end return size(x) end
    lib = start(d)
    eq(d.files[f], 1000) eq(#lib:saved()[1].clips, 2)
end

function tests.only_files_of_this_mod_are_ever_deleted()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1)
    d.text = d.text:gsub("clip=[^|]*", "clip=../other.txt"):gsub("^([^\n]*\n)", "%1trash=other.replay\n")
    d.files["../other.txt"], d.files["other.replay"] = 1, 1
    lib = start(d) lib:newRun(GOLD)
    eq(d.files["../other.txt"], 1) eq(d.files["other.replay"], 1)
end

-- The stats of a run are in a file of their own, which goes wherever the run goes.
local function withStats(d, run) local f = L.statsFile(run.id) d.files[f] = 10 return f end

function tests.stats_are_deleted_with_an_unsaved_run()
    local d = fake() local lib = start(d)
    local f = withStats(d, lib:newRun(GOLD)) clip(lib, d, 1) lib:finish("loss")
    eq(d.files[f], 10)
    lib:lobby{ fromRun = true, canContinue = false }
    eq(count(d.files), 0)
end

function tests.stats_stay_with_a_saved_run_until_it_is_deleted()
    local d = fake() local lib = start(d)
    local run = lib:newRun(GOLD) local f = withStats(d, run) clip(lib, d, 1) lib:save()
    lib:lobby{ fromRun = true, canContinue = false }
    eq(d.files[f], 10)
    lib:delete(run.id)
    eq(count(d.files), 0)
end

-- Saving in the middle of a run is remembered with the island: something worth finding again has just happened.
function tests.the_moment_of_saving_is_remembered()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1)
    local f = lib:beginClip{ island = 2, type = "Arena", map = "Tropical_Arena_A" }
    d.files[f] = 1000
    eq(lib:save(31.5), "saved") eq(lib:save(40), "already")
    lib:endClip(60) clip(lib, d, 3)
    lib:lobby{ fromRun = true, canContinue = true }
    lib = start(d)
    local clips = lib:saved()[1].clips
    eq(clips[1].saved, nil) eq(clips[2].saved, 31.5) eq(clips[3].saved, nil)
    eq(L.savedMoment(lib:saved()[1]).island, 2) eq(L.savedMoment(lib:saved()[1]).at, 31.5)
    -- an island played again after continuing: that moment is no longer in the replay
    lib:continueRun(continueAt(2))
    eq(L.savedMoment(lib:current()), nil)
end

function tests.saving_between_islands_marks_the_end_of_the_last_one()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1)
    lib:save(nil)
    eq(lib:current().clips[1].saved, 60)
end

function tests.saving_a_finished_run_marks_nothing()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1) lib:finish("win")
    eq(lib:save(nil), "saved") eq(L.savedMoment(lib:current()), nil)
end

function tests.a_failed_save_marks_nothing()
    local d = fake() local lib = start(d)
    lib:newRun(GOLD) clip(lib, d, 1)
    d.writable = false
    eq(lib:save(nil), "failed") eq(L.savedMoment(lib:current()), nil)
end

-- So are the positions noted from a recording (see moves.lua).
function tests.positions_are_deleted_with_their_recording()
    local d = fake() local lib = start(d)
    local id = lib:newRun(GOLD).id
    local f, g = clip(lib, d, 1), clip(lib, d, 2)
    eq(L.movesFile(f), f:gsub("replay$", "moves"))
    d.files[L.movesFile(f)], d.files[L.movesFile(g)] = 5, 5
    lib:save() lib:lobby{ fromRun = true, canContinue = false }
    eq(count(d.files), 4)
    d.files[f] = nil -- (deleted by hand)
    lib = start(d)
    eq(count(d.files), 2)
    lib:delete(id)
    eq(count(d.files), 0)
end

function tests.stats_of_a_run_without_recordings_are_deleted()
    local d = fake() local lib = start(d)
    withStats(d, lib:newRun(GOLD))
    lib:lobby{ fromRun = true, canContinue = false }
    eq(count(d.files), 0)
end

function tests.locked_stats_are_deleted_at_the_next_start()
    local d = fake() local lib = start(d)
    local f = withStats(d, lib:newRun(GOLD)) clip(lib, d, 1) lib:finish("loss")
    d.locked = f
    lib:lobby{ fromRun = true, canContinue = false }
    eq(d.files[f], 10)
    d.locked = nil
    start(d)
    eq(count(d.files), 0)
end

local names, failed = {}, {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    local ok, err = pcall(tests[name])
    if not ok then failed[#failed + 1] = name .. ": " .. tostring(err) end
end
if #failed > 0 then error("\n  " .. table.concat(failed, "\n  "), 0) end
