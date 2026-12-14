# Web hub API (game side)

The web hub is the Base44 app at the repository root (live at
https://vegan-prism-strike-arena.base44.app). The game talks to it through five
JSON endpoints under `/api/public-routes/game/`, implemented in
`src/routes/api/public-routes/game/` with the shared logic in `src/lib/hub.server.js`.
In the game, the `Hub` autoload (`scripts/hub/hub.gd`) does all of it; the title
screen shows its card (`scripts/hub/hub_panel.gd`).

## Linking a PC (device code flow)

1. `POST link-start` `{device_name, platform}` → `{code, poll_secret, verify_url, expires_in, interval}`.
   Anyone may call it; it creates a pending link that expires after 10 minutes.
2. The game opens `verify_url` (`/link?code=ABCD-2345`). The player signs in to the hub
   and presses **Link this PC**.
3. The game polls `POST link-poll` `{code, poll_secret}` every `interval` seconds:
   `202 {status:"pending"}`, then once `200 {status:"linked", token, player}`;
   `410` when the code expired or was used. The token is handed out exactly once.
4. The game keeps the token in `user://hub.cfg` and sends it as
   `Authorization: Bearer <token>`. The hub stores only SHA-256 hashes of tokens and
   poll secrets. Players can sign a PC out on **My career**; the game can sign itself
   out with `POST unlink`.

`GET me` (bearer) returns the linked player's public profile, so the title screen can
show their name and level. A `401` means the token was revoked; the game forgets it.

## Reporting a match

At the end of every match the host (or the solo player) builds one report with
`MatchReport.build(game)` (`scripts/match_report.gd`, schema `prismstrike.match/1`,
shared with telemetry) and `game.match_reported` hands it to `Hub.submit_match`, which
sends `POST match-results` with the host's own bearer token. Online clients never report.

Every human line carries `hub_id`, the player's public profile id (never a token).
The host learns remote players' ids from `Net._hub_hello`, which each client sends
right after joining and again if it links while connected.

The hub:
- rejects a reporter who is not one of the human players (`403`);
- dedupes on `match_id` (`409`, which the game treats as success);
- ignores fields it does not know, caps the report at 12 players and 64 KB;
- credits the career of every line whose `hub_id` is a real profile, once per player;
- keeps every line, bots included, for the per-hero stats page.

Unsent reports wait in `user://hub_outbox/` (at most 20) and are retried on the next
start. A `4xx` other than `401`/`429` drops the report, since retrying cannot help.

Known limit: the host's game is trusted for the numbers and for which hub ids took
part, as with any player-hosted game. Good enough among friends; a dedicated server
would be the fix if ranked play ever matters.

## Invite codes

Five more endpoints (`invite-create`, `invite-join`, `invite-poll`, `invite-send`,
`invite-close`) let friends join a player-hosted game by a short code, with WebRTC
connection details swapped through the hub. They need no hub account. See
[invite-codes.md](invite-codes.md).

## Settings and flags

- Hub URL: `--hub-url=<url>`, env `PRISMSTRIKE_HUB_URL`, or `url` under `[hub]` in
  `user://hub.cfg`; otherwise the live hub.
- `--hub-link`: link at start without touching `user://` (for tests; the mock approves
  at once).
- `--autotest --hero=<id>`: the smoke test with an autopilot player instead of six bots.

## Test

`tools/hub_test.sh [seconds]` runs `tools/hub_mock.py` (a stand-in with the same
checks as the hub) and plays a linked solo match and a linked host + client online
match; it passes when exactly two reports arrive (the client must not report) and the
online one carries both players' hub ids. CI runs it after the smoke test. The hub's
server logic has its own test: `npm run test:hub`.
