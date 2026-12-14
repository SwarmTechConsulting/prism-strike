# Audio

Every sound and both music loops are synthesised by [`tools/audio/generate.py`](../../tools/audio/generate.py) from oscillators, filtered noise, envelopes and a convolution reverb. They are original, so there are no licences or credits to track.

```sh
pip install numpy scipy        # ffmpeg with libvorbis is also needed for the music
python3 godot/tools/audio/generate.py
```

- `sfx/*.wav`: 16-bit mono, 32 kHz. Loaded by name through `scripts/sfx.gd` (`Sfx.get_stream("explosion")`). A name with no file falls back to a tiny in-code synth, so the game never goes silent.
- `music/menu.ogg` (96 BPM, twilight synth pads) and `music/match.ogg` (128 BPM, driving): seamless loops, crossfaded by the `Audio` autoload.

To use recorded or commissioned sounds instead, drop a WAV or Ogg with the same name over the generated one. Good CC0 sources when the network allows: Kenney's audio packs, Sonniss GDC bundles (royalty free) and freesound.org (filter by CC0).

## Sound names

| Group | Names |
| --- | --- |
| Weapons | shotgun, sniper, auto, burst, drone, dry_fire, reload_start, reload_end, impact |
| Movement | footstep, jump, land, slide |
| Abilities | dash, slam, drone_deploy, orb_launch, heal_field, mine_place |
| Ultimates | ult_overdrive, ult_beam, ult_aura, ult_barrage, ult_turret, ult_team_heal, ult_ready |
| Combat | explosion, hit, headshot, kill, hurt, death, respawn, heal, pickup, streak |
| Interface | ui_hover, ui_click, ui_confirm, ui_back, ui_select_hero, countdown, countdown_go, victory, defeat |
