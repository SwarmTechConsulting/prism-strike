# PrismStrike: Godot client

The match in Godot 4.7: Phase 0 slice, Phase 1 core feel, the first real map, and the polish pass (menus, settings, sound, music and effects). The Base44 app stays the web hub (login, lobby, career); this project is the game client, shipped first as a PC download for Linux, Windows and macOS.

## What is in it

- **Front end:** a title screen over a slow fly-by of the arena with a rotating featured hero, a hero select with a live 3D preview, role groups, stats and the full kit, bot difficulty and Lock In, then a 3, 2, 1, FIGHT countdown.
- **Pause (Esc):** resume, settings, leave match or quit to desktop.
- **Settings:** look and scoped sensitivity, invert Y, field of view, master, music, effects and interface volume, window mode, V-Sync, frame cap, a Low to Ultra quality preset, render scale (FSR below 100%), bot difficulty, damage numbers and crosshair colour. Saved to `user://settings.cfg`, which is `~/.local/share/godot/app_userdata/PrismStrike/` on Linux, `%APPDATA%\Godot\app_userdata\PrismStrike\` on Windows and `~/Library/Application Support/Godot/app_userdata/PrismStrike/` on macOS.
- **End of match:** a victory, defeat or draw banner, the MVP on a turntable, both team tables, and play again, change hero or main menu.

- **Map: Lumen Terrace.** A rooftop arena on a white megastructure at twilight, over a neon city. Roofed spawn rooms with three exits, a raised skywalk down the west side (ramps at both ends, a balcony with a ramp into the centre), a roofed colonnade down the east side with windows onto the centre, a prism monolith in the control ring, planters and graphite crates for cover, and a perch per side over the centre lane. Built in `scripts/arena.gd`; see [art/arena/README.md](art/arena/README.md) for textures and the sky.
- **Heroes:** all six, with weapons, abilities and ultimates from `data/heroes.json`:
  - Bulwark: Breach Scattergun, Ram Plate dash, Kinetic Overdrive
  - Nova: Twin Vectors, Shockwave Palm, Iron Hurricane
  - Prism: Longview Rail with scope, Wisp Drone, Starfall Lance
  - Cinder: Ember Lance, homing Seeker Orb, Meteor Chorus
  - Aegis: Caduceus Sidearm, Bloom Field, Aegis Bloom (team heal and overshield)
  - Gearwork: Rivet Driver, Snare Mine (burst and slow), Cogstorm Turret
- **Match:** Respawn Clash from `data/modes.json`: 3v3, first to 25 or 5 minutes. You join blue with two bots against three red bots, with one fighter, one mage and one healer per team.
- **Movement:** sprint, crouch-slide out of a sprint, coyote-time jumps, jump buffering, air control, and ledge mantling.
- **Combat:** hitscan pellets with spread, per-weapon recoil, damage falloff (not on the rail), 1.5x headshots, overshield, reloads, ultimate charge from damage dealt, health packs.
- **Bots:** navmesh pathing and a small utility brain: retreat to health packs when low, break line of sight while reloading or under heavy fire, fighters flank, healers trail the most wounded ally. Easy, normal and hard tiers change only reaction time and aim error.
- **Feedback:** hit, headshot and kill markers and sounds, floating damage numbers, arcs that point at whoever is shooting you, damage flash, a low-health vignette, elimination banners with double and triple elim callouts, and a death camera that turns to whoever got you.
- **Animation and effects:** heroes play idle, run, shooting, hit flinch and death clips, flash white when hit, and shatter into prism shards after the death clip. Muzzle flashes, impact sparks, explosions with smoke and light, dash trails, heal motes, a two-layer Starfall Lance beam, projectile trails and spawn columns (`scripts/vfx.gd`).
- **HUD:** team score boxes with progress bars and clock, hero portrait with segmented health and shield, ammo with reload bar, radial ability and ultimate meters, styled kill feed (headshots marked, your kills in gold), Tab scoreboard.
- **Sound and music:** 47 effects and two music loops (menu and match), all synthesised by `tools/audio/generate.py`, so they are original with no licences to track. Footsteps, landings, reloads and per-ability and per-ultimate sounds are positional, with buses for music, effects and interface. See [art/audio/README.md](art/audio/README.md).

Hero models and effects are still placeholders; Phase 2 of the plan replaces them with real art.

## Run it

1. Install [Godot 4.7](https://godotengine.org/download/) (standard build, no .NET needed).
2. Open Godot, choose **Import**, and select `godot/project.godot`.
3. Press **F5**, pick a hero, and click into the window to capture the mouse.

Controls: WASD move, Shift sprint, Ctrl or C crouch and slide, Space jump, left mouse fire, right mouse aim, R reload, E ability, Q ultimate, Tab scores, Esc to pause.

## Desktop builds

`export_presets.cfg` has Linux (x86_64), Windows (x86_64) and macOS (universal, ad-hoc signed) presets. The **Godot build** GitHub Actions workflow runs the smoke test and exports all three on every pull request and push to main that touches `godot/`; download them from the run's **Artifacts**. To export locally, install the 4.7.1 export templates (Editor > Manage Export Templates) and run:

```sh
godot --headless --path godot --export-release "Linux" export/linux/PrismStrike.x86_64
godot --headless --path godot --export-release "Windows" export/windows/PrismStrike.exe
godot --headless --path godot --export-release "macOS" export/macos/PrismStrike.zip
```

The macOS build is not notarised, so the first launch needs right-click > Open.

## Headless smoke test

Runs an all-bot 3v3 (random heroes, role-locked) with no window and exits 0 when the navmesh bakes and bots trade kills:

```sh
godot --headless --path godot --import   # first run on a fresh clone, or after adding scripts or models
godot --headless --path godot --fixed-fps 60 -- --autotest --seconds=90
```

To capture a screenshot (needs a display): `-- --screenshot=out.png --screen=title` (or `select`, `settings`), `--hero=cinder` for a first-person view in a match, `--hero=nova --screen=pause` for the pause menu, `--hero=bulwark --screen=results --seconds=12` for the end screen, and `--view=x,y,z,tx,ty,tz` for the map from a fixed camera with the HUD hidden (for example `--view=60,42,78,0,0,8` for the overview). Screenshots live in `docs/screenshots/`.

## Hero models

Put a model at `art/heroes/<hero_id>.glb` and that hero uses it in place of the placeholder capsule. See [art/heroes/README.md](art/heroes/README.md) for scale, facing and animation names.

## Hero data

`data/heroes.json` and `data/modes.json` are exported from `src/lib/game/heroes.js` and `modes.js`, so the web hub and the game read the same numbers. Re-export after changing the JavaScript:

```sh
node godot/tools/export-hero-data.mjs
```
