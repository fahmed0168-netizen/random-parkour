# Random Parkour (Godot 3)

A 3D parkour game where every course is randomly generated. Made with Godot 3.5 (GLES2 renderer, so it runs on old GPUs like a GT 210).

## Play

- **Windows:** download `RandomParkour-windows.zip` from the Releases page, unzip, double-click `RandomParkour.exe`. One file, nothing to install.
- **Browser (PC):** https://fahmed0168-netizen.github.io/random-parkour/ (WebGL1, needs a mouse and keyboard).

## Levels

| Level | Platforms | Checkpoints | Hazards |
|---|---|---|---|
| Easy | 25 | 4 | none |
| Medium | 40 | 3 | moving + crumbling platforms |
| Hard | 60 | 2 | moving + crumbling platforms, narrow beams, long gaps |
| Custom | 10 to 150 | off, or any number (0 to 99) | choose moving / crumbling on or off, difficulty 1 to 10, optional seed |

Every gap is computed from the real jump physics, so every generated course can be finished. Type the same seed in Custom to replay a course.

## Controls

WASD / arrows move, mouse looks, Space jumps (hold for a higher jump), Shift runs, R respawns at the last checkpoint, Esc pauses.

## Menus

The menu look and animations (drifting dark background, sheen buttons, slide transitions between screens, the left/right level-name swap, tabs, toggles) are modeled on THE MAZE.

## Build

Open the folder in Godot 3.5.3 and run, or export with the included `export_presets.cfg` (Windows Desktop, HTML5). Font: Rajdhani (OFL), in `fonts/`.

`--bot=easy|medium|hard [--seed=N] [--types]` runs the built-in test bot headless; it was used to check that generated courses are completable.
