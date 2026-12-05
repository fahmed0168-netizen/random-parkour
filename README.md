# Random Parkour (Godot 3)

A 3D parkour game where every course is randomly generated. Made with Godot 3.5 (GLES2 renderer, so it runs on old GPUs like a GT 210).

## Play

- **Windows:** download `RandomParkour-windows.zip` from the Releases page, unzip, double-click `RandomParkour.exe`. One file, nothing to install.
- **Browser (PC):** https://fahmed0168-netizen.github.io/random-parkour/ (WebGL1, needs a mouse and keyboard).

## Levels

Inspired by Roblox obbies (and "Get chased by random stuff in an obby"). Bright plastic platforms, sunny sky. You have a health bar (100%). Nothing kills you instantly: hazards only take health.

| Level | Platforms | Checkpoints | Hazards |
|---|---|---|---|
| Easy | 25 | 4 | lava strips |
| Medium | 40 | 3 | moving + crumbling platforms, lava strips, spinning bars |
| Hard | 60 | 2 | all of the above, narrow beams, long gaps |
| Custom | 10 to 150 | off, or any number | moving / crumbling / hazards on or off, difficulty 1 to 10, optional seed |
| Endless | infinite | every 8 platforms | course generates ahead and gets harder; score = platforms reached |

Every gap is computed from the real jump physics, so every generated course can be finished. Type the same seed in Custom to replay a course.

## Health and hazards

- Lava strip: 15% per tick while you stand in it.
- Spinning bar: 25% and a knockback, then a short grace period.
- Falling into the void: 25% and you respawn at the last checkpoint.
- Checkpoints refill health (Endless: +30%). At 0% you respawn at the last checkpoint (Endless: run over).

## NPC chaser (toggle on every mode)

Turn on NPC CHASER on the level screen (or in Custom). A timer counts down, then a goofy face rushes from the start to the end of the course. If it sees you or touches you, you are caught instantly. In Endless it comes back in waves, faster each time. The faces are drawn by me (a derp potato, a screaming cat, a cursed chick), not real photos.

## New in v1.2.0

- Obby look, health bar, hazards that damage instead of killing.
- No sprint: the character is naturally fast. Better ground and air control.
- Slide (Shift) with a stamina bar that only the slide uses.
- Endless mode, NPC chaser toggle on every mode.
- The main menu no longer lists the controls (see Settings > Controls).

## Controls (defaults)

WASD / arrows move, mouse looks, Space jumps (hold for a higher jump), Shift slides, C crouches, V switches first/third person, R respawns at the last checkpoint, Esc pauses. All keys except Esc and the arrows can be changed in Settings.

## Menus

The menu look and animations (drifting dark background, sheen buttons, slide transitions between screens, the left/right level-name swap, tabs, toggles) are modeled on THE MAZE.

## Build

Open the folder in Godot 3.5.3 and run, or export with the included `export_presets.cfg` (Windows Desktop, HTML5). Font: Rajdhani (OFL), in `fonts/`.

`--bot=easy|medium|hard [--seed=N] [--types]` runs the built-in test bot headless; it was used to check that generated courses are completable.
