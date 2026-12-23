"""Compares the enemies' bullets noted by the enemy_shots scenario:

    python tools/compare_bullets.py <x_rec.txt> <x_play.txt>

The replay makes these bullets again from the enemies' recorded actions, so time and place differ a little: a bullet
counts as played when one of the same kind and enemy appears within 0.25 s. Exit code 1 when one is missing or extra."""
import collections
import os
import sys


def read(path):
    kinds = collections.defaultdict(list)
    if not os.path.exists(path):  # (nothing was noted: an island without enemy bullets)
        return kinds
    for line in open(path):
        part = line.split()
        if part and part[0] == "bullet":
            kinds[" ".join(part[3:5])].append(float(part[1]))
    return kinds


recorded, played = read(sys.argv[1]), read(sys.argv[2])
bad = False
for kind in sorted(set(recorded) | set(played)):
    left, missing = sorted(played[kind]), []
    for time in sorted(recorded[kind]):
        near = min(left, key=lambda t: abs(t - time), default=None)
        if near is not None and abs(near - time) <= 0.25:
            left.remove(near)
        else:
            missing.append(time)
    bad = bad or bool(missing or left)
    print(f"  {kind}: {len(recorded[kind])} recorded, {len(missing)} missing {missing or ''}, {len(left)} extra {left or ''}")
sys.exit(1 if bad else 0)
