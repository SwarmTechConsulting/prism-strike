# Match result: `prismstrike.match/1`

One JSON object per finished match, built by `scripts/match_report.gd`
(`MatchReport.build(game)`). The host of an online match, or the player of a solo
match, builds it once when the match ends, and `game` emits it as
`match_reported(report)`. The same object goes to:

- the **web hub** (`Hub` autoload, `POST {HUB}/api/public-routes/game/match-results`), which credits careers for linked players and keeps every line for hero stats;
- **PostHog**, as one `match_completed` event plus one `hero_result` event per player line (names and hub ids removed; see [telemetry.md](telemetry.md));
- the **local match log** `user://telemetry/matches.jsonl`.

Versioning: adding a field keeps `/1`. Renaming or removing a field bumps to `/2`. Readers ignore fields they don't know.

## Match

| Field | Type | Notes |
| --- | --- | --- |
| `schema` | string | `"prismstrike.match/1"` |
| `match_id` | string | UUID v4 made by the host at match start. Dedupe key. |
| `game_version` | string | `application/config/version`, e.g. `"0.5.0"` |
| `platform` | string | `OS.get_name()` of the reporter: `Linux`, `Windows`, `macOS` |
| `online` | bool | player-hosted online match |
| `mode` | string | `tdm`, `elim`, `control`, `payload`, ... (`data/modes.json`) |
| `map` | string | e.g. `lumen_terrace` |
| `started_at`, `ended_at` | string | ISO 8601 UTC, e.g. `2026-12-14T07:09:21Z` |
| `duration_s` | number | seconds of play |
| `score` | object | `{"blue": int, "red": int}` |
| `winner` | string | `blue`, `red` or `draw` |
| `reporter_id` | string | the reporter's anonymous install id (`user://telemetry/install_id`) |
| `mode_stats` | object | per-mode numbers from `game.rules.stats()`, e.g. control `captures`, `held_blue`; payload `core`, `furthest_*`; elimination `rounds`, `round_winners`. `{}` for Respawn Clash |
| `players` | array | one line per player slot, below |

## Player line

| Field | Type | Notes |
| --- | --- | --- |
| `slot` | int | slot id (online) or index |
| `name` | string | display name |
| `team` | string | `blue` or `red` |
| `hero` | string | hero id, e.g. `nova` |
| `role` | string | `fighter`, `mage` or `healer` |
| `bot` | bool | |
| `bot_difficulty` | string or null | `easy`, `normal`, `hard` for bots |
| `hub_id` | string | linked web hub account id, `""` for bots and unlinked players |
| `kills`, `deaths` | int | |
| `damage` | int | damage dealt, shields included |
| `healing` | int | hero healing given (Bloom Field, Aegis Bloom), not health packs |
| `ultimates` | int | ultimates used |
| `mvp` | bool | most kills, then most damage |
| `abilities` | int | abilities used |
| `damage_taken` | int | |
| `headshot_kills` | int | kills whose final hit was a headshot |
| `damage_by` | object | `damage` split by source: `{"weapon": int, "ability": int, "ultimate": int}` (game 0.5+; drones, mines and the orb count as ability, the turret, beam and meteors as ultimate) |
| `ult_kills` | int | kills whose final hit came from this hero's ultimate (beam, meteors, turret, shockwave, aura) |
| `ult_charge_s` | number | average seconds this player took to charge an ultimate (from joining or from the last ultimate); 0 if none charged |
| `ults_charged` | int | how many ultimates reached full charge (the count behind `ult_charge_s`) |
| `seconds_played` | number | time in the match for this line |
| `left_early` | bool | the slot changed hands mid-match: a human left (a bot took over) or a bot was replaced by a joining player. The slot's new holder gets its own line. |

## Example

```json
{
  "schema": "prismstrike.match/1",
  "match_id": "138f93bb-6d11-444b-8b4f-bd49be524c01",
  "game_version": "0.5.0", "platform": "Linux", "online": false,
  "mode": "tdm", "map": "lumen_terrace",
  "started_at": "2026-12-14T07:09:21Z", "ended_at": "2026-12-14T07:14:21Z", "duration_s": 300.0,
  "score": {"blue": 25, "red": 19}, "winner": "blue",
  "reporter_id": "b56b1a7b-b8e2-4a92-ba3b-aa766922ec33",
  "players": [
    {"slot": 0, "name": "You", "team": "blue", "hero": "nova", "role": "fighter", "bot": false,
     "bot_difficulty": null, "hub_id": "", "kills": 9, "deaths": 4, "damage": 3120, "healing": 0,
     "ultimates": 2, "mvp": true, "abilities": 14, "damage_taken": 2210, "headshot_kills": 2,
     "damage_by": {"weapon": 2300, "ability": 610, "ultimate": 230},
     "seconds_played": 300.0, "left_early": false}
  ]
}
```
