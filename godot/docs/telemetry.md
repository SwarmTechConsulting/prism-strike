# Telemetry: crash reports and match stats

The game can send two things, both optional and both off until keys are added:

- **Crash and error reports** to [GlitchTip](https://glitchtip.com) (open source, Sentry-compatible; any Sentry-protocol server works with the same DSN).
- **Match and hero balance stats** to [PostHog](https://posthog.com) (product analytics, free tier of 1M events a month).

Code: `scripts/telemetry/telemetry.gd` (autoload `Telemetry`), `scripts/telemetry/telemetry_logger.gd`, `scripts/match_report.gd`. The match payload is documented in [match-result-schema.md](match-result-schema.md); the web hub receives the same object.

## What is sent

| When | Where | What |
| --- | --- | --- |
| Game starts | PostHog `app_started` | game version, OS and version, renderer, GPU name and vendor, CPU name and cores, RAM, a random session id |
| A match ends (host or solo player only) | PostHog `match_completed` + one `hero_result` per player | mode, map, online, duration, score, winner; per player: hero, role, bot or human, kills, deaths, damage, healing, damage taken, abilities, ultimates, headshot kills, MVP, time played, win/loss/draw |
| A script or engine error | GlitchTip | error text, file and line, the GDScript call stack, the same system details as above. Each distinct error once per session, at most 25 per session |
| Launch after a crash or force quit | GlitchTip + PostHog `app_crashed` / `app_unclean_exit` | "Game crashed" with the crash line and the last 120 lines of the previous run's log (Godot writes its C++ and GDScript backtrace there) |

Every event carries a random install id (`user://telemetry/install_id`) and nothing else that identifies the player: no names, no hub account ids, no IP-based person profiles (`$process_person_profile: false`), no chat. Player names stay in the match report that goes to the web hub, which needs them for careers, and in the local match log.

Online play is player-hosted, so the **host** reports the match for everyone in it. Clients only report their own errors and crashes.

Nothing is lost offline: each report waits in `user://telemetry/outbox/` (at most 100) and goes out on the next launch.

## Opting out

Any one of these turns all sending off:

- **Settings > Gameplay > Privacy > Share crash reports and match stats: Off** (on by default; the title screen footer shows the current state once keys are set).
- Launch with `--no-telemetry`.
- Environment variable `PRISMSTRIKE_TELEMETRY=0`, or `DO_NOT_TRACK=1`.

The editor and headless runs (the CI smoke test, bot sims) never send unless `PRISMSTRIKE_TELEMETRY=1` is set.

Separately, every finished match is appended to `user://telemetry/matches.jsonl` on the player's own machine (rotated at 8 MB), whatever the setting. It never leaves the machine by itself; it feeds the local balance report below.

## Setup (what to add)

Both keys are **client keys**: they can only send events, not read data, and are meant to ship inside a game. They still stay out of git: CI bakes them into the builds from repository secrets.

1. **PostHog.** Sign up at posthog.com (EU or US cloud) and create a project. Copy **Project settings > Project API key** (starts with `phc_`).
2. **GlitchTip.** Sign up at app.glitchtip.com (or self-host), create an organization and a project (platform: *Other*), and copy its **DSN** (`https://<key>@app.glitchtip.com/<id>`). In the project's alert settings, add an email alert so new crashes reach you.
3. **GitHub > repository Settings > Secrets and variables > Actions**:
   - Secret `PRISMSTRIKE_POSTHOG_KEY`: the `phc_` key.
   - Secret `PRISMSTRIKE_GLITCHTIP_DSN`: the DSN.
   - Variable `PRISMSTRIKE_POSTHOG_HOST`: `https://eu.i.posthog.com` (EU cloud, the default) or `https://us.i.posthog.com` (US cloud).

   The **Godot build** workflow then writes `godot/telemetry.cfg` before exporting, so the Linux, Windows and macOS builds from its Artifacts report. Builds made before the secrets were added do not.
4. **For the balance report from PostHog** (optional, see below): in PostHog, **Settings > Personal API keys > Create**, scope **Query: Read**, limited to this project. Add it as secret `POSTHOG_PERSONAL_API_KEY`, and the project id (the number in the PostHog URL, `/project/<id>`) as secret `POSTHOG_PROJECT_ID`. If you use the US cloud, also add variable `POSTHOG_APP_HOST` = `https://us.posthog.com`.

For a local build or the editor, copy `telemetry.example.cfg` to `godot/telemetry.cfg` (git-ignored) and fill it in, or set `PRISMSTRIKE_POSTHOG_KEY`, `PRISMSTRIKE_POSTHOG_HOST` and `PRISMSTRIKE_GLITCHTIP_DSN`. A `telemetry.cfg` next to the game executable, or in the user data folder, also works.

### Check it works

```sh
# an error report: appears in GlitchTip within a minute
PRISMSTRIKE_TELEMETRY=1 godot --path godot -- --telemetry-test
# a crash: the game crashes on purpose; launch it again and "Game crashed" appears in GlitchTip
PRISMSTRIKE_TELEMETRY=1 godot --path godot -- --telemetry-crash-test
# match stats: a 30 s bot match; then PostHog > Activity shows match_completed and hero_result
PRISMSTRIKE_TELEMETRY=1 godot --headless --path godot --fixed-fps 60 -- --autotest --seconds=30
```

## Viewing hero balance

`tools/telemetry/balance_report.py` (Python 3, no installs) writes one HTML page: win rate per hero with its 95% interval, pick share, K/D, kills, deaths, damage, healing and damage taken per 10 minutes, abilities per minute, ultimates, headshot kills and MVP rate. A hero is flagged only when its whole interval sits above or below 50% over at least 20 decided games, so small samples don't raise false alarms.

- **Every player, from PostHog:** run the **Hero balance report** workflow from the GitHub Actions tab (it also runs every Monday) and download `hero-balance-report` from the run's Artifacts. It has an all-lines report and a humans-only one, and prints the table on the run's summary page. Locally: `POSTHOG_PERSONAL_API_KEY=... POSTHOG_PROJECT_ID=... python3 godot/tools/telemetry/balance_report.py --posthog --days 14 --humans-only`.
- **Your own matches:** `python3 godot/tools/telemetry/balance_report.py` reads this machine's match log.
- **Before there are players:** `godot/tools/telemetry/balance_sim.py --per-combo 17 --log /tmp/sim.jsonl` plays 204 all-bot matches headless across every map and mode, four at a time (about 17 minutes on 4 cores), then `python3 godot/tools/telemetry/balance_report.py --log /tmp/sim.jsonl`. Add `-- --blue=prism --red=cinder` to fix heroes for a matchup test (open roles stay random). The report splits each hero's damage into weapon, ability and ultimate. `bot_sim.sh` still plays matches one at a time on the default map. Bots aim alike whatever the hero, so this shows a hero's kit strength, not how hard it is to play.

Filters: `--mode`, `--map`, `--humans-only`, `--min-version 0.5.0` (after a balance patch), `--days`.

In PostHog itself you can also chart `hero_result` events directly, for example a trend of `hero_result` broken down by `hero`, filtered to `result = win`.

The web hub also shows per-hero stats from the same match results.
