-- Test mod for tools/game_test.sh, never installed for play: runs one scenario in the game.
-- It prints "[RT] ..." lines; see drive.lua. "RESULT PASS" or "RESULT FAIL" ends the test.
local here = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/"):match("^(.*)/")
local drive = require("drive")
-- (the mod's own files, to read its list of recordings with its own code)
package.path = package.path .. ";" .. here:gsub("ReplayTest/Scripts$", "CrabReplay/Scripts") .. "/?.lua"

local ok, err = pcall(dofile, here .. "/scenarios/" .. drive.options.SCENARIO .. ".lua")
if not ok then drive.finish(false, tostring(err)) end
