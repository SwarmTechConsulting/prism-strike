# PrismStrike: Godot greybox

A greybox build of the match in Godot 4.7 (Phase 0 slice plus Phase 1 core feel). The Base44 app stays the web hub (login, lobby, career); this project is the game client.

## What is in it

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
- **Feedback:** hit, headshot and kill markers and sounds, floating damage numbers, arcs that point at whoever is shooting you, damage flash.
- **HUD:** score and clock, health with shield and status, ammo, ability and ultimate meters, kill feed, Tab scoreboard, hero select and results screens.
- **Sound:** placeholder effects synthesised in code (`scripts/sfx.gd`), so there are no audio files or licences yet.

The arena, heroes and effects are placeholders on purpose. Phase 2 of the plan replaces them with real art.

## Run it

1. Install [Godot 4.7](https://godotengine.org/download/) (standard build, no .NET needed).
2. Open Godot, choose **Import**, and select `godot/project.godot`.
3. Press **F5**, pick a hero, and click into the window to capture the mouse.

Controls: WASD move, Shift sprint, Ctrl or C crouch and slide, Space jump, left mouse fire, right mouse aim, R reload, E ability, Q ultimate, Tab scores, Esc to release the mouse.

## Headless smoke test

Runs an all-bot 3v3 (random heroes, role-locked) with no window and exits 0 when the navmesh bakes and bots trade kills:

```sh
godot --headless --path godot --import   # first run on a fresh clone, or after adding scripts or models
godot --headless --path godot --fixed-fps 60 -- --autotest --seconds=90
```

To capture a screenshot (needs a display): `-- --screenshot=out.png` shows hero select, and adding `--hero=cinder` captures a first-person view.

## Hero models

Put a model at `art/heroes/<hero_id>.glb` and that hero uses it in place of the placeholder capsule. See [art/heroes/README.md](art/heroes/README.md) for scale, facing and animation names.

## Hero data

`data/heroes.json` and `data/modes.json` are exported from `src/lib/game/heroes.js` and `modes.js`, so the web hub and the game read the same numbers. Re-export after changing the JavaScript:

```sh
node godot/tools/export-hero-data.mjs
```
