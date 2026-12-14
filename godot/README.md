# PrismStrike: Godot client

The match in Godot 4.7: Phase 0 slice, Phase 1 core feel, and the first real map. The Base44 app stays the web hub (login, lobby, career); this project is the game client.

## What is in it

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
- **Feedback:** hit, headshot and kill markers and sounds, floating damage numbers, arcs that point at whoever is shooting you, damage flash.
- **HUD:** score and clock, health with shield and status, ammo, ability and ultimate meters, kill feed, Tab scoreboard, hero select and results screens.
- **Sound:** placeholder effects synthesised in code (`scripts/sfx.gd`), so there are no audio files or licences yet.

Hero models and effects are still placeholders; Phase 2 of the plan replaces them with real art.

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

To capture a screenshot (needs a display): `-- --screenshot=out.png` shows hero select, adding `--hero=cinder` captures a first-person view, and `--view=x,y,z,tx,ty,tz` captures the map from a fixed camera with the HUD hidden (for example `--view=60,42,78,0,0,8` for the overview).

## Hero models

Put a model at `art/heroes/<hero_id>.glb` and that hero uses it in place of the placeholder capsule. See [art/heroes/README.md](art/heroes/README.md) for scale, facing and animation names.

## Online play (player-hosted)

One player hosts and everyone else joins them. There are no dedicated servers and no third-party relay, and it works the same on Windows, macOS and Linux (Godot's built-in ENet and UPnP).

1. **Host:** on the hero select screen, type a name in the **Play online** panel and click **Host a game**. The panel shows the address friends should use. On a home network the game also asks the router to open UDP port 7777 (UPnP); if the router refuses, forward UDP 7777 to the host PC by hand for internet play. The first time, Windows may ask to let PrismStrike through the firewall.
2. **Join:** pick the host from **Games on your network**, or type their address (`IP` or `IP:port`) and click **Join**.
3. Everyone picks a hero (click a hero card), optionally switches team, and the host clicks **Start match**. Bots fill every empty slot up to 3v3 and cover the roles the humans left open.
4. Players can join a match in progress: they take over a bot (and its hero). If someone leaves, a bot takes their slot back. After the match the host's **Play again** returns everyone to the lobby.

How it works (`scripts/net/`):

- `net.gd` (autoload `Net`): connection, lobby, LAN discovery beacon (UDP 7778), UPnP.
- `net_match.gd`: in-match traffic. The host runs the real match (bots, damage, abilities, projectiles, health packs, score, clock) and sends snapshots at 30 Hz. Each client moves its own hero locally for instant response and sends its position and aim every tick; shots and abilities go to the host as requests. The host resolves a client's shots against where targets were on that client's screen (lag compensation, up to 500 ms), using the same pellet seed so tracers match. Other players are drawn 100 ms behind the newest snapshot, interpolated.
- `net_puppet.gd`: a combatant this machine does not simulate (a remote human on the host; everyone else on a client).
- `lobby_panel.gd`: the small Play online panel. It is self-contained so the menu redesign can restyle or move it.

Command line (handy for testing two copies on one PC): `-- --host[=port]`, `-- --join=address[:port]`, `-- --name=Sam`, `-- --hero=nova`.

## Headless online test

A host and a client play a real-time match on localhost, each driven by an autopilot through the normal inputs, with bots in the other slots. A third copy joins mid-match (taking a bot's slot) and leaves again. It passes when every copy reports PASS, the host credits the client's lag-compensated hits, and host and client agree on the final score:

```sh
godot/tools/net_test.sh 60   # seconds of match time; set GODOT=/path/to/godot if needed
```

## Hero data

`data/heroes.json` and `data/modes.json` are exported from `src/lib/game/heroes.js` and `modes.js`, so the web hub and the game read the same numbers. Re-export after changing the JavaScript:

```sh
node godot/tools/export-hero-data.mjs
```
