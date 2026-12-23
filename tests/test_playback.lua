-- Positions, speeds and jump targets of a replay.
local P = require("playback")
local function at(t, l) local a, b = P.jump(t, l) return a .. ">" .. b end
local function eq(got, want) if got ~= want then error("got " .. tostring(got) .. ", want " .. tostring(want), 2) end end

eq(at(50, 95), "44>50") eq(at(2, 95), "0>2") eq(at(50.7, 95), "44>50.7") -- the engine jumps to whole seconds only
eq(at(-5, 95), "0>0") eq(at(500, 95), "88>94") eq(at(5, 0.5), "0>0") -- before the start, past the end, a tiny clip
eq(P.faster(1), 2) eq(P.faster(4), 4) eq(P.slower(0.1), 0.1) eq(P.slower(0.5), 0.25)
eq(P.clock(95), "1:35") eq(P.clock(0), "0:00") eq(P.clock(3661), "61:01") eq(P.clock(59.9), "0:59")

-- a click on the timeline: x, the bar's left edge and width, the recording's length
eq(P.timeAt(960, 460, 1000, 90), 45)
eq(P.timeAt(100, 460, 1000, 90), 0)
eq(P.timeAt(1900, 460, 1000, 90), 90)
