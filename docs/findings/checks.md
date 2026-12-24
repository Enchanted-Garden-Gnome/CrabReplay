# Recording and playback on real runs

Checked on 2026-12-22 with game build 2470 and UE4SS 4.0.0, before any menus were made. The scenarios are in
`tools/ReplayTest/Scripts/scenarios`; run them with `tools/game_test.sh <name>`.

| Check | How | Result |
|---|---|---|
| Every shot of the crab | `shots`, 20 runs, about 100 shots a second | 26,278 of 26,278 replayed; after a jump none missing either |
| A run over 7 islands, with a shop and an elite island | `islands`, a different weapon on each | one recording per island; 477 of 477 shots, every enemy, beam, strike and damage area |
| Weapons | `islands`, several runs | 13 weapons, among them Auto Rifle, Minigun, Flamethrower, Rocket Launcher and Lightning Scepter |
| First and last moments of an island | `edges`, a numbered shot in every frame | every shot from the crab's first frame on; the crab cannot shoot once it has entered a portal |
| Enemies' bullets | `enemy_shots`, 4 runs | 472 recorded; 1 missing and 6 extra in the replay (see below) |
| Jumps | `long_clip`, a 10-minute recording | 0.05 to 1.1 s; lands within 0.3 s; nothing stands still afterwards |
| Jumps in a big fight (2026-12-23) | `scrub` with `JUMPS=12`, island 81, hundreds of enemies, all 500 bullets in use | 0.3 to 1.2 s; before version 1.0.1 up to 5 s |
| Dragging on the timeline (2026-12-23) | `scrub`, islands 51 and 81, and a 10-minute recording of 12 MB | 4 pictures a second, 3 in the long one; the camera is there in every frame |
| Cost of recording, island 28 | `load`, recorder on and off in turns | 4.1 % fewer frames with 75 enemies, 7.6 % with 18; about 110 shots a second |
| Size | same | 1.7 to 7.3 MB a minute |
| Fidelity (2026-12-23) | `fidelity` with `PORTAL=4`, hidden, island 28, 42 enemies | 3.5, 2.2 and 1.6 MB a minute at 30, 15 and 8 snapshots a second; no shot missing at any of them; no difference in frame time, not even with a snapshot in every frame (measured to about 4 %) |
| Windows folder compression | `load` with `COMPACT=1` | only 25 % smaller, and 13 % fewer frames while recording: not used |
| Save files | `save_files` | watching a replay changes no save, settings or Crab Trials file |

## Found and fixed

- The first volley after arriving was lost: the recorder misses the first frames after it starts. It now starts while
  the island is still loading.
- After some jumps the picture stood still for up to 4.5 s and then skipped ahead. The engine writes a recording in
  pieces and does not load the next piece for some seconds after a jump. Now each recording is one piece without
  snapshots.
- Jumps landed up to a second early: the engine's jump command cuts off fractions of a second.
- After returning to the lobby the mod could read objects that no longer existed.
- The recorder's clock went on while the game was paused: the replay stood still there and ended too early, by the
  length of the pause. Now it stops with the game (`long_clip` with `PAUSE=10`), and a replay ignores the recorded pause.
- A recording the engine cannot play leaves you in the lobby; after two in a row the mod says so (`broken`).
- Leaving a replay at any moment while it starts ends in a working lobby (`escape`, 54 times).
- Continuing a run carries on the same replay (`continue`), and Quick Restart starts a new one (`restart`).
- Half of the game's bullets fly for more than 3 s, the longest for 6 s, so a jump starts 6 s before its target.
- Jumping crashed the game when the bullet pool was empty at that moment: the player took the level manager from
  before the jump for the new one, kept it, and read it after the engine had deleted it. Now it is never kept.
- Jumps in big fights took up to 5 s: with every bullet in use, each shot searched the whole game for unused ones, over
  a thousand times in one jump. Now it waits 0.05 s after a search that found none.
- One frame after a jump showed the sea: the engine deletes the camera, unless it belongs to the player's controller.

## Known limits

- The still that hides a jump has no names and health bars, and its colours are about 2 to 3 % off.
- In a big fight a jump can land up to a second late: the run-up is 8 times as fast, and a frame there can be long.

- The enemies' bullets are not in the recording: the replay makes them again from the enemies' recorded actions. When
  a volley ends, playback can be a frame off, and one bullet too many or too few appears.
- Frame rates varied a lot between turns, so the cost of recording is only known to a few percent.
- The 10-minute recordings had few enemies (1.2 MB a minute). A fight that is both long and big was not measured; jumps
  and previews have more to replay there and will take longer.
- An island's recording is held in memory until the crab leaves it, and is lost if the game crashes there.
- The end screen was not reached (a test must not end a run, that counts for challenges), and runs with friends are
  not recorded.
