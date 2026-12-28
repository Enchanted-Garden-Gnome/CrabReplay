# ⚠️ WARNING: THIS PROJECT WAS VIBE CODED ⚠️

> **This mod was built almost entirely by an AI coding assistant, directed by a human.** It has
> automated tests and has been checked in the real game, but nobody has reviewed every line by
> hand. Expect rough edges.

---

# Crab Replay

A Crab Champions mod that records every run and lets you watch it again: fly around freely or follow
your crab, pause, slow down, speed up, and jump to any moment.

## Saving a run

Every single-player run is recorded by itself, unless you [turn recording off](#settings). **It is only kept if you save it:**

- Choose **Save Replay** in the pause menu, or press **F9**, at any time during a run. The whole run is
  saved, including what comes after. The moment you saved is marked in pink in the list of islands, on the
  replay's timeline and in the run stats, so you can find it again.
- Or click **Save Replay** on the end screen, win or lose.

A run you didn't save is deleted when it is over and you are back in the lobby. If you quit in the
middle of a run and continue it later, the recording goes on too. The game may put you back a few
islands; those are then recorded again, and the new version replaces the old one.

**Quick Restart starts a new run:** save first if you want to keep the one you are leaving.

## The menu during a run

Once the run is saved, **F9** opens a menu for it. It only opens when there is nothing to fight: after the island is
cleared, in a shop, or on the victory island. The game goes on behind it.

- **Run Stats** shows the timeline of the run so far.
- **Stop Recording** ends the recording and the stats of this run at once. What was recorded until then stays, and
  you can still save it. It cannot be started again in the same run; the next run is recorded as usual.
- **Settings** is the same page as in the lobby, for example to choose a lower fidelity for the later islands.

Replays can only be watched from the lobby.

## Watching

Press **F9** in the lobby, or choose **Replays** in the pause menu there. Choose a run, then the island to start from. The next islands follow by
themselves.

| Control | What it does |
|---|---|
| Space | pause and play |
| `,` and `.` | slower and faster: 0.1x, 0.25x, 0.5x, 1x, 2x, 4x |
| Left and Right | 5 seconds back or on |
| Click or drag on the timeline | go to that moment; while you drag you see each moment, smoothly where you have already watched |
| C | switch between following the crab and flying freely |
| Right mouse button + mouse | turn the view |
| Mouse wheel | distance, while following |
| W A S D, Q E, Shift | fly forward, left, back, right, down, up, faster |
| H | hide or show the controls, for clean pictures |
| Esc | back to the lobby |

You can also fly around while the replay is paused. All of these keys can be changed, except Esc and the mouse.

## Run stats

**Run Stats** in the pause menu or on the end screen shows the run as a timeline, from left to right. A saved
run has its **Stats** in the replay menu.

- Every island shows the portal you picked and the ones you passed on, the items you picked, and graphs of
  your health, shields, kills and crystals over time. Kills count from zero on every island, with the run's total
  beside them; crystals are what you were holding. Runs recorded before these two graphs existed show only the numbers.
- Islands and rewards have the symbols that float in the game's portals. Arena and Horde share the crossed swords:
  Arena's are orange, Horde's blue. Each pair of red axes is a challenge.
- Shields are the health of your armor plates: 100 each, and 100 more for every level of Tempered.
- Click anywhere on the timeline to choose a moment. **Show inventory** lists everything you had at that
  moment, with levels, enhancements and what each item had gained by then.
- **More stats** has the damage, crystals, purchases, what you left behind, and which items grew there.
- **Watch from here** starts the replay at that moment (only for saved runs, from the replay menu).

The buttons in the game's menus need the mouse; they cannot be chosen with a controller or the keyboard.

## Install

1. Install [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) into the game's
   `CrabChampions/Binaries/Win64` folder.
   This puts `dwmapi.dll` and a `ue4ss` folder there.
2. Download `CrabReplay-<version>.zip` from the
   [latest release](https://github.com/Enchanted-Garden-Gnome/CrabReplay/releases/latest) or from
   [Nexus Mods](https://www.nexusmods.com/crabchampions/mods/59) and unzip it.
3. Copy its `CrabReplay` folder into `Binaries/Win64/ue4ss/Mods/`, so that you get
   `ue4ss/Mods/CrabReplay/Scripts/main.lua`. The `enabled.txt` in it switches the mod on.
4. Start the game and press **F9** in the lobby: the replay menu opens.

**Update:** close the game and copy the new `CrabReplay` folder over the old one, replacing the files. Your settings
and replays are kept.

**Uninstall:** delete that folder. Your recordings stay until you delete them (see [Good to know](#good-to-know)).

## Settings

**To stop recording,** press **F9** in the lobby and click **RECORDING: ON**. It then says **RECORDING: OFF**, and no
replays or stats are made until you turn it on again. Saved replays can still be watched, and continuing a
saved run leaves its replay as it is.

**Settings**, next to it, has everything else:

- the key that saves a run and opens the menu (F9);
- the replay fidelity: how often movement is recorded, 30 (**High**), 15 (**Medium**) or 8 (**Low**) times a second. **Low**
  makes files about half as large, but movement in the replay less smooth. It hardly changes the frame rate; to get back
  all that recording costs, stop recording. Every shot is recorded at each of them. It stays as you set it, also for later runs;
- how fast the camera turns and flies;
- the keys for watching. Click one, then press the new key. If another control has that key, the two are swapped.

Changes work at once. They are kept in `CrabReplay/Scripts/settings.txt`, which the mod makes on its first start.
Other mods may use the same keys, which the page cannot see.

## Good to know

- **Space:** 2 to 7 MB per minute, the most in big fights. Recordings are in
  `%LOCALAPPDATA%\CrabChampions\Saved\Demos`, in files that start with `crabreplay_`. Windows' own
  folder compression is not worth it there: it saves a quarter of the space, but costs frames while
  recording.
- **Speed of the game:** recording cost 4 to 8 % of the frame rate on a late island.
- **Your own shots are all there.** The enemies' bullets are not stored by the game; the replay makes
  them again from what each enemy did, so now and then there is one too many or too few.
- **After a jump** the replay starts 6 seconds early and hurries to the moment you asked for, so that
  the bullets in the air are there. That takes about a second; until then you see a still of the picture.
- **Dragging on the timeline** is smooth over the parts you have already watched, also in an earlier session. Enemies and
  bullets are then stand-ins: close to where they really were, without explosions, crystals or attack animations.
  Parts you have not watched yet show one picture after the other. The positions are kept in `.moves` files next
  to the recordings, about 1 to 3 MB per watched minute, and are deleted with the replay.
- The recording has no health, ammo or items on screen, and it can only play forward.
- Not recorded: runs with friends, the lobby, Arcade and Holdout.
- If the game crashes, or you close it in the middle of an island, that island is missing from the
  replay. Pausing is fine: the replay leaves the pause out.
- Replays can only be watched alone, not with friends in your lobby.
- An update of the game can make old replays unwatchable. The menu shows which ones were made with
  another version.

Tested on early access v2470.

## Development

- `python tests/run.py`: quick tests of the rules (needs `pip install -r requirements-dev.txt`).
- `tools/deploy.sh`: installs the mod from this folder into the game.
- `tools/game_test.sh <scenario>`: runs one of the scenarios in `tools/ReplayTest/Scripts/scenarios`
  in the real game with a test mod, and puts your saves and settings back. Some use the real mouse and
  keyboard: leave the PC alone meanwhile. If a test is killed, `tools/restore.sh` puts your files back.

`CrabReplay/Scripts/main.lua` connects the parts; each file says at its top what it does. What the
recorder can and cannot do was measured in [docs/findings/checks.md](docs/findings/checks.md).

**Releases are automatic.** Every push to `main` runs the tests. If `CrabReplay/Scripts/version.lua` has a version that
isn't released yet, the zip is built, published here and uploaded to Nexus Mods. To release: change that version, add its section to
[CHANGELOG.md](CHANGELOG.md), and push.

## License

[MIT](LICENSE). The pictures in `CrabReplay/Symbols` show symbols from Crab Champions and belong to its makers.
