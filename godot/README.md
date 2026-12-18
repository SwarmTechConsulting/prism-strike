# PrismStrike: Godot client

The match in Godot 4.7: Phase 0 slice, Phase 1 core feel, the polish pass (menus, settings, sound, music and effects), and three maps with four modes. The Base44 app stays the web hub (login, lobby, career); this project is the game client, shipped first as a PC download for Linux, Windows and macOS.

## What is in it

- **Front end:** a title screen over a slow fly-by of the arena with a rotating featured hero, a match setup screen (mode and map, with the chosen map flying by behind it), a hero select with a live 3D preview, role groups, stats and the full kit, bot difficulty and Lock In, then a 3, 2, 1, FIGHT countdown.
- **Pause (Esc):** resume, settings, leave match or quit to desktop.
- **Settings:** look and scoped sensitivity, invert Y, field of view, master, music, effects and interface volume, window mode, V-Sync, frame cap, a Low to Ultra quality preset, render scale (FSR below 100%), time of day, weather and ambient life, volumetric fog, bullet marks, bot difficulty, damage numbers, crosshair colour and screen shake. Saved to `user://settings.cfg`, which is `~/.local/share/godot/app_userdata/PrismStrike/` on Linux, `%APPDATA%\Godot\app_userdata\PrismStrike\` on Windows and `~/Library/Application Support/Godot/app_userdata/PrismStrike/` on macOS.
- **End of match:** a victory, defeat or draw banner, the MVP on a turntable, both team tables, and play again, change hero or main menu.

- **Maps:** three, each with spawns, health packs, a control zone and an escort track, so every mode plays on every map (`scripts/maps/`, listed in `scripts/maps/maps.gd`).
  - **Lumen Terrace.** A rooftop arena on a white megastructure at twilight, over a neon city. Roofed spawn rooms with three exits, a raised skywalk down the west side (ramps at both ends, a balcony with a ramp into the centre), a roofed colonnade down the east side with windows onto the centre, a prism monolith in the control ring, planters and graphite crates for cover, and a perch per side over the centre lane. Built in `scripts/maps/lumen_terrace.gd`; see [art/arena/README.md](art/arena/README.md) for textures and the sky.
  - **Halo Crescent.** A curved white terrace high on a megastructure at dusk, wrapped round an open light well, with giant white arches across the sky. Curved spawn rooms against the outer wall, four raised terraces with ramps, glass bridges east and west to a hub round a white spire (the control zone), and the escort track round the east side. Falling into the well is the drop. `scripts/maps/halo_crescent.gd`.
  - **Neon Vault.** An indoor esports hall under neon light rigs: a round stage in the middle with six ramps, a holo pillar and a hanging light halo (the control zone), 4 m catwalks down both sides, crates and low walls on the floor, and a crowd in team colours behind the glass. `scripts/maps/neon_vault.gd`.
- **Heroes:** all six, with weapons, abilities and ultimates from `data/heroes.json`:
  - Bulwark: Breach Scattergun, Ram Plate dash, Kinetic Overdrive
  - Nova: Twin Vectors, Shockwave Palm, Iron Hurricane
  - Prism: Longview Rail with scope, Wisp Drone, Starfall Lance
  - Cinder: Ember Lance, homing Seeker Orb, Meteor Chorus
  - Aegis: Caduceus Sidearm, Bloom Field, Aegis Bloom (team heal and overshield)
  - Gearwork: Rivet Driver, Snare Mine (burst and slow), Cogstorm Turret
- **Modes** (`data/modes.json`, rules in `scripts/modes/`): 3v3, you join blue with two bots against three red bots, one fighter, one mage and one healer per team.
  - **Respawn Clash:** first to 25 eliminations or the most at 5 minutes, 3 s respawns.
  - **Prism Control:** king of the hill. Stand in the zone alone to capture it (4 s, faster with more heroes); the owner banks a point a second while no enemy stands in it. First to 100 or most at 5 minutes, 4 s respawns.
  - **Prism Escort:** one prism core on a track through the middle. Stand next to it to push it towards the enemy gate (faster with more pushers, stopped by any enemy beside it). Deliver it to win, or be deeper into enemy ground at 5 minutes. 5 s respawns.
  - **Elimination:** one life per round, first to three rounds. A round goes to the team that wipes the other, or, when its 75 s clock runs out, to the team with more heroes standing.
  - The HUD shows the objective state under the score (capturing, contested, metres to the gate, heroes alive) and a marker over the zone or the core.
- **Movement:** sprint, crouch-slide out of a sprint, coyote-time jumps, jump buffering, air control, and ledge mantling.
- **Launch pads** (`scripts/maps/launch_pad.gd`): glowing pads that throw you along a fixed arc to high ground or across a gap: centre-west up to the skywalk and the centre lane up to each perch on Lumen Terrace, across the light well onto the hub on Halo Crescent, and from the floor up onto the catwalks in Neon Vault. The arc is aimed from where you step on, so you always land on the spot; players can steer a little in flight. Bots path through them (navigation links), and every peer runs the same arc, so they need no netcode.
- **Combat:** hitscan pellets with spread, damage falloff (not on the rail), 1.5x headshots, overshield, reloads, ultimate charge from damage dealt, health packs.
- **Weapon feel** (`data/weapon_feel.json`, `scripts/weapons/`): each hero has their own first-person gun and arms in pearl, suit colour and glow (scattergun with a working pump, twin SMGs firing alternately, a scoped rail with charge coils, a casting gauntlet with a floating ember crystal, a halo pistol, a rivet driver with a clicking drum). They sway with the mouse, bob with steps, lower to a sprint pose, come up to aim, kick back on each shot, run a reload animation timed to the weapon with matching sounds, and rise in after a respawn; they draw with their own field of view and never clip into walls. Recoil follows a fixed per-weapon pattern that resets when you let go, spread blooms under sustained fire and opens while moving or jumping (player only: bots and balance numbers are unchanged), and the crosshair gap shows the real spread. Tracers fly at bullet speed (a spiralling beam for the rail, burning bolts for the Ember Lance), shots leave glowing scorch marks, guns have a close shot plus a long distance tail, near misses whizz past, and the rail has a full scope with a charge ring. Camera shake is adjustable.
- **Bots:** navmesh pathing and a small utility brain: retreat to health packs when low, break line of sight while reloading or under heavy fire, fighters flank, healers trail the most wounded ally. In Prism Control and Prism Escort they play the objective: they head for the zone or the spot behind the core, fight on the move, and hold there. Easy, normal and hard tiers change only reaction time and aim error.
- **Feedback:** hit, headshot and kill markers (they pop and scale with damage) and sounds, floating damage numbers, arcs that point at whoever is shooting you, damage flash, a low-health vignette, elimination banners with double and triple elim callouts, and a death camera that turns to whoever got you.
- **Animation and effects:** heroes play idle, run, shooting, hit flinch and death clips, flash white when hit, and shatter into prism shards after the death clip. Muzzle flashes, impact sparks, explosions with smoke and light, dash trails, heal motes, a two-layer Starfall Lance beam, projectile trails and spawn columns (`scripts/vfx.gd`).
- **HUD:** team score boxes with progress bars and clock, hero portrait with segmented health and shield, ammo with reload bar, radial ability and ultimate meters, styled kill feed (headshots marked, your kills in gold), Tab scoreboard.
- **Sound and music:** 47 effects and two music loops (menu and match), all synthesised by `tools/audio/generate.py`, so they are original with no licences to track. Footsteps, landings, reloads and per-ability and per-ultimate sounds are positional, with buses for music, effects and interface. See [art/audio/README.md](art/audio/README.md).

- **Materials:** CC0 PBR texture sets from ambientCG (floors, pearl panels, brushed metal, hex deck, terrazzo, formwork concrete, white and black marble, tread plate, lawn, bark, suit weave and armour grain) with normal, roughness and occlusion maps, on all three maps and every hero. Soft grime patches break up the big tiled floors, and puddles appear in the rain. See [art/materials/CREDITS.md](art/materials/CREDITS.md).
- **Living scenery** (`scripts/scenery/`): planters with grass and puffy shrubs and blossom trees that sway in the wind, team banners rippling on the spawn fronts and Neon Vault's walls, animated holographic billboards over the city, airships circling the arenas, and a crowd in Neon Vault that bobs, jumps and holds up phone lights. Looks only; none of it is built in headless runs.
- **Atmosphere** (`data/atmosphere.json`, `scripts/maps/atmosphere.gd`): per-map time of day (golden hour, dusk, night) that relights sky, sun, fog and lamps; rain on the outdoor maps with wet, glossy floors; volumetric fog on High and Ultra; reflection probes; drifting petals over Lumen Terrace, light motes over Halo Crescent and dust in Neon Vault's stage lights; air traffic looping round the skyline; sweeping spotlights and a turning hologram in Neon Vault. All of it is in Settings > Video > Atmosphere; Clear turns the extras off.

Hero models are still placeholders built from CC0 bodies; Phase 2 of the plan replaces them with real art.

## Run it

1. Install [Godot 4.7](https://godotengine.org/download/) (standard build, no .NET needed).
2. Run `godot/tools/webrtc/fetch.sh` once (downloads the WebRTC add-on that invite codes use).
3. Open Godot, choose **Import**, and select `godot/project.godot`.
4. Press **F5**, pick a hero, and click into the window to capture the mouse.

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
godot --headless --path godot --fixed-fps 60 -- --autotest --seconds=90 --map=neon_vault --mode=payload
godot/tools/smoke_all.sh 90   # every map in every mode (12 matches, about a minute)
```

In objective modes the test also checks the bots played the objective (captured the zone, moved the core, or finished a round). `--map` and `--mode` work for every flag below too.

To capture a screenshot (needs a display): `-- --screenshot=out.png --screen=title` (or `select`, `settings`), `--hero=cinder` for a first-person view in a match, `--hero=nova --screen=pause` for the pause menu, `--hero=bulwark --screen=results --seconds=12` for the end screen, `--screen=match` for the match setup screen, and `--view=x,y,z,tx,ty,tz` for the map from a fixed camera with the HUD hidden (for example `--view=60,42,78,0,0,8` for the Lumen Terrace overview). Add `--autotest --shot-at=30` to a `--view` shot to catch bots playing the objective 30 seconds in. Screenshots live in `docs/screenshots/`.

Performance: `-- --perf` prints one line a second with frame rate, worst frame, draw calls, triangles and video memory (works in the menu and with `--autotest --hero=nova`). The first launch picks a graphics preset for the GPU (High on a dedicated card, Medium on integrated graphics, Low at 75% render scale on a software renderer); Settings > Video shows the GPU in use. The 3D textures' `.import` files are committed on purpose (VRAM compression and mipmaps): keep them when adding texture sets.

## Hero models

Put a model at `art/heroes/<hero_id>.glb` and that hero uses it in place of the placeholder capsule. See [art/heroes/README.md](art/heroes/README.md) for scale, facing and animation names.

## Crash reports and match stats

The game can send crash and error reports (GlitchTip) and anonymous per-hero match stats (PostHog) for balancing. Nothing is sent until keys are added, and players can turn it off in **Settings > Gameplay > Privacy**. Setup, what is sent, and the hero balance report: [docs/telemetry.md](docs/telemetry.md). The match result the host sends (also to the web hub): [docs/match-result-schema.md](docs/match-result-schema.md).

## Online play (player-hosted)

One player hosts and everyone else joins them. There are no dedicated game servers, and it works the same on Windows, macOS and Linux.

1. **Host:** on the hero select screen, type a name in the **Play online** panel, then either:
   - **Host with invite code** (internet play, no port forwarding): the panel shows a six-character code to send to friends. The games connect peer to peer through NAT punchthrough, with a relay fallback; the web hub only passes the code. See [docs/invite-codes.md](docs/invite-codes.md), including the one-time step that turns on the free relay.
   - **Host on LAN / by IP**: the panel shows the address friends should use. On a home network the game also asks the router to open UDP port 7777 (UPnP); if the router refuses, forward UDP 7777 to the host PC by hand for internet play. The first time, Windows may ask to let PrismStrike through the firewall.
2. **Join:** type the code under **Join with a code**, pick the host from **Games on your network**, or type their address (`IP` or `IP:port`) and click **Join**.
3. The host picks the mode and map (**Change mode or map** in the panel); everyone else sees the pick in the panel and the map behind the menu. Everyone picks a hero (click a hero card), optionally switches team, and the host clicks **Start match**. Bots fill every empty slot up to 3v3 and cover the roles the humans left open.
4. Players can join a match in progress: they take over a bot (and its hero). If someone leaves, a bot takes their slot back. After the match the host's **Play again** returns everyone to the lobby.

How it works (`scripts/net/`):

- `net.gd` (autoload `Net`): connection, lobby, LAN discovery beacon (UDP 7778), UPnP.
- `invite.gd`: invite codes over WebRTC, with the web hub as the go-between (needs `tools/webrtc/fetch.sh` once after cloning).
- `net_match.gd`: in-match traffic. The host runs the real match (bots, damage, abilities, projectiles, health packs, score, clock) and sends snapshots at 30 Hz. Each client moves its own hero locally for instant response and sends its position and aim every tick; shots and abilities go to the host as requests. The host resolves a client's shots against where targets were on that client's screen (lag compensation, up to 500 ms), using the same pellet seed so tracers match. Other players are drawn 100 ms behind the newest snapshot, interpolated.
- `net_puppet.gd`: a combatant this machine does not simulate (a remote human on the host; everyone else on a client).
- `lobby_panel.gd`: the small Play online panel. It is self-contained so the menu redesign can restyle or move it.

Command line (handy for testing two copies on one PC): `-- --host[=port]`, `-- --join=address[:port]`, `-- --invite-host`, `-- --invite-join=CODE`, `-- --name=Sam`, `-- --hero=nova`.

## Headless online test

A host and a client play a real-time match on localhost, each driven by an autopilot through the normal inputs, with bots in the other slots. A third copy joins mid-match (taking a bot's slot) and leaves again. It passes when every copy reports PASS, the host credits the client's lag-compensated hits, and host and client agree on the final score:

```sh
godot/tools/net_test.sh 60   # seconds of match time; set GODOT=/path/to/godot if needed
HOST_ARGS="--map=halo_crescent --mode=elim" godot/tools/net_test.sh 60   # the host picks the map and mode; clients follow the lobby
INVITE=1 godot/tools/net_test.sh 60   # the same over invite codes (WebRTC, local stand-in hub)
```

## Hero data

`data/heroes.json` and `data/modes.json` are exported from `src/lib/game/heroes.js` and `modes.js`, so the web hub and the game read the same numbers. Re-export after changing the JavaScript:

```sh
node godot/tools/export-hero-data.mjs
```
