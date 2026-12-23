-- Playback arithmetic: speeds, jump targets, time text. Pure logic.
local playback = {}

playback.SPEEDS = { 0.1, 0.25, 0.5, 1, 2, 4 }

-- Bullets already in the air are missing right after a jump, so a jump lands this many seconds early and runs
-- forward to its target. The longest-lived bullets of the game fly for 6 seconds.
playback.RUNUP = 6

function playback.faster(speed)
    for _, s in ipairs(playback.SPEEDS) do if s > speed then return s end end
    return speed
end

function playback.slower(speed)
    for i = #playback.SPEEDS, 1, -1 do if playback.SPEEDS[i] < speed then return playback.SPEEDS[i] end end
    return speed
end

-- Where a jump to `target` starts (a whole second: the engine's jump command cuts off the rest), and the target
-- itself, kept inside the recording (a second before its end, so there is something to see).
function playback.jump(target, length)
    target = math.max(0, math.min(target, length - 1))
    return math.max(0, math.floor(target - playback.RUNUP)), target
end

-- The moment under a click at x on a timeline.
function playback.timeAt(x, left, width, length)
    return math.max(0, math.min(1, (x - left) / width)) * length
end

function playback.clock(seconds)
    seconds = math.floor(seconds)
    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

return playback
