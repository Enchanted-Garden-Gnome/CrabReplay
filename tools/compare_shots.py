"""Compares what a test noted (see tools/ReplayTest/Scripts/shots.lua):

    python tools/compare_shots.py <recorded.txt> <played.txt> [--from SECONDS]

Every shot (start point, kind, who fired it), enemy, beam, strike, damage area, melee, dash and so on that was
recorded must have been played, and nothing else. With --from, only shots recorded after that moment must be there
(a jump lands there), and the rest is not compared. Exit code 1 on any difference."""
import collections
import itertools
import sys

args = [a for a in sys.argv[1:] if not a.startswith("--")]
start = float(args.pop()) if "--from" in sys.argv else None


def read(path):
    shots, others = [], collections.Counter()
    for line in open(path):
        part = line.split()
        if part and part[0] == "shot":
            shots.append((float(part[1]), tuple(part[2:])))
        elif part:
            others[" ".join(part)] += 1
    return shots, others


(recorded, others), (played, played_others) = read(args[0]), read(args[1])
left = collections.Counter(key for _, key in played)


def nearby(key):
    """The same shot, also when a coordinate was rounded the other way."""
    x, y, z = map(int, key[0].split(","))
    for dx, dy, dz in sorted(itertools.product((0, -1, 1), repeat=3), key=lambda d: sum(map(abs, d))):
        yield (f"{x + dx},{y + dy},{z + dz}",) + key[1:]


missing, allowed = [], 0
# (from the last to the first: a crab that stands still fires the same shot again and again, and after a jump it is the
# early ones that may be missing)
rounded = []
for time, key in reversed(recorded): # the exact ones first, or a neighbour could take their place
    if left[key] > 0:
        left[key] -= 1
    else:
        rounded.append((time, key))
for time, key in rounded:
    match = next((k for k in nearby(key) if left[k] > 0), None)
    if match:
        left[match] -= 1
    elif start is not None and time < start + 0.2:
        allowed += 1
    else:
        missing.append((time, key))
missing.reverse()
extra = sum(left.values())
enemy = sum("BP_Enemy" in key[2] for _, key in recorded)
print(f"  shots: {len(recorded)} recorded ({enemy} by enemies), {len(played)} played, {len(missing)} missing, {extra} extra"
      + (f" ({allowed} from before the jump)" if start is not None else ""))
bad = bool(missing or extra)
if missing:
    kinds = collections.Counter(key[1:] for _, key in missing)
    print("  missing from", missing[0][0], "to", missing[-1][0], "s of", recorded[-1][0], "s:", dict(kinds.most_common(6)))
if extra:
    print("  extra:", dict(collections.Counter(k[1:] for k, n in left.items() for _ in range(n)).most_common(6)))
if start is None:
    print(f"  others: {sum(others.values())} recorded, {sum(played_others.values())} played:", dict(others.most_common()))
    if others != played_others:
        print("  not played:", dict(others - played_others), "| only played:", dict(played_others - others))
        bad = True
sys.exit(1 if bad else 0)
