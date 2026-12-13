# PrismStrike: Phase 0 Godot slice

A greybox vertical slice of the match, built in Godot 4.7, to test the plan's engine decision. The Base44 app stays the web hub (login, lobby, career); this project is the game client.

## What is in it

- **Heroes:** Bulwark (Breach Scattergun, Ram Plate dash, Kinetic Overdrive) and Prism (Longview Rail with scope, Wisp Drone, Starfall Lance). Numbers come from `data/heroes.json`.
- **Match:** Respawn Clash from `data/modes.json`: 3v3, first to 25 or 5 minutes. You join blue with two bots against three red bots.
- **Movement:** sprint, crouch-slide out of a sprint, coyote-time jumps, jump buffering, air control, and ledge mantling.
- **Combat:** hitscan pellets with spread, damage falloff (not on the rail), 1.5x headshots, reloads, ultimate charge from damage dealt, health packs.
- **Bots:** navmesh pathing, the range bands and strafing from the web prototype's `bots.js`, and three difficulty tiers that change only reaction time and aim error.
- **HUD:** score and clock, health, ammo, ability and ultimate meters, crosshair with hit, headshot and kill markers, damage flash, kill feed, Tab scoreboard, hero select and results screens.

The arena, heroes and effects are placeholders on purpose. Phase 2 of the plan replaces them with real art.

## Run it

1. Install [Godot 4.7](https://godotengine.org/download/) (standard build, no .NET needed).
2. Open Godot, choose **Import**, and select `godot/project.godot`.
3. Press **F5**, pick a hero, and click into the window to capture the mouse.

Controls: WASD move, Shift sprint, Ctrl or C crouch and slide, Space jump, left mouse fire, right mouse aim, R reload, E ability, Q ultimate, Tab scores, Esc to release the mouse.

## Headless smoke test

Runs an all-bot 3v3 with no window and exits 0 when the navmesh bakes and bots trade kills:

```sh
godot --headless --path godot --fixed-fps 60 -- --autotest --seconds=90
```

## Hero data

`data/heroes.json` and `data/modes.json` are exported from `src/lib/game/heroes.js` and `modes.js`, so the web hub and the game read the same numbers. Re-export after changing the JavaScript:

```sh
node godot/tools/export-hero-data.mjs
```
