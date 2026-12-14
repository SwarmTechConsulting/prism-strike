# Invite codes (online play without port forwarding)

The host clicks **Host with invite code** and gets a six-character code such as
`K7QF2M`. Friends type it under **Join with a code** and click **Join**. Nobody
opens a port or knows anyone's IP address. It works the same on Windows, macOS and
Linux. **Host on LAN / by IP** (ENet, UPnP, port 7777) is still there for LAN parties
and for anyone who prefers it.

## How it works

1. **Code.** The host's game asks the web hub for a room
   (`POST /api/public-routes/game/invite-create`) and shows the code.
2. **Swap connection details.** A friend's game joins the room with the code
   (`invite-join`). The two games then swap WebRTC connection details (an offer, an
   answer and a handful of ICE candidates) through the room's small mailbox
   (`invite-send`, `invite-poll`). This takes one to three seconds.
3. **Peer to peer.** The games connect directly. **STUN** (free public servers from
   Cloudflare and Google) tells each game its public address, which is enough to
   punch through most home routers (NAT punchthrough).
4. **Relay fallback.** When both players sit behind strict NATs (some mobile
   hotspots, university and office networks), a direct path is impossible and the
   traffic goes through a **TURN relay** instead. The hub hands each player
   short-lived TURN credentials when a TURN key is configured (below). Without one,
   those players see "Could not connect to the host", and everyone else still connects.

Match traffic never touches the hub, which only passes a few small messages per
player while they join. The host stays authoritative exactly as in LAN play: the
lobby, rpcs and match code are unchanged, only the transport differs
(`WebRTCMultiplayerPeer` instead of `ENetMultiplayerPeer`).

Pieces:

- Game: `scripts/net/invite.gd` (`InviteLink`, owned by `Net`), the **Play online**
  panel in `scripts/net/lobby_panel.gd`, and the official Godot WebRTC extension
  ([godotengine/webrtc-native](https://github.com/godotengine/webrtc-native), MIT) in
  `addons/webrtc_native/`. The extension is downloaded rather than committed (33 MB of
  native libraries): run `godot/tools/webrtc/fetch.sh` once after cloning. CI runs
  it before exporting, so the release builds include it. Without it, LAN and IP play
  work and the invite buttons say the add-on is missing.
- Hub: `src/lib/invite.server.js`, routes `src/routes/api/public-routes/game/invite-*.js`,
  entities `InviteRoom` and `InviteGuest` (admin-only, written only by server code).

## Turning on the relay (recommended, free)

Cloudflare's TURN service is free for the first 1,000 GB of relayed traffic a month.
A relayed match uses a few megabytes per relayed player, and most players connect
directly, so a small group will not come near the limit.

1. Sign in at [dash.cloudflare.com](https://dash.cloudflare.com) (a free account is
   enough; no domain needed).
2. Open **Realtime** (it may be listed as **Calls** on older dashboards), then
   **TURN Server**, and click **Create**. Name it `prismstrike`.
3. Cloudflare shows a **Turn Token ID** and an **API Token**. Copy both now; the API
   token is shown only once.
4. In the Base44 dashboard, open the **Prism Strike** app, go to **Settings >
   Secrets** (or run `base44 secrets set` from the repository), and add:
   - `CF_TURN_KEY_ID` = the Turn Token ID
   - `CF_TURN_API_TOKEN` = the API Token
5. That is all. New invite codes include relay credentials (valid six hours), and the
   games already in players' hands use them; no new build is needed.

To check it, host with a code on one network (for example a phone hotspot) and join
from another. If the secrets are missing or wrong, the hub quietly falls back to
STUN only.

## Limits and expiry

- A code works while the host's game is open (the game checks in every few seconds)
  and stops three minutes after the host quits, or at once when they click **Leave**.
  If the host's PC sleeps and the code lapses, the game opens a new code; players
  already in stay connected.
- Up to twelve join attempts per code (failed ones count) and five players besides
  the host, as in LAN play.
- An invite host does not appear under **Games on your network**; LAN friends can
  use the code too.

## Test

`INVITE=1 godot/tools/net_test.sh 40` runs the regular online test (host, client, a
latecomer who joins mid-match and leaves) over invite codes, with `tools/hub_mock.py`
standing in for the hub. CI runs it after the hub test. The hub's mailbox logic is
covered by `npm run test:hub`.

The local test connects over localhost, so it does not exercise real NAT
punchthrough or the TURN relay; check those with two networks as above.
