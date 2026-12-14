import { createFileRoute } from "@tanstack/react-router";
import { secrets } from "base44:runtime";
import { POLL_INTERVAL, iceServers, joinInput, joinRoom } from "@/lib/invite.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";
import { inviteHandler } from "@/lib/invite-route.server";

// A friend's game joins a room by code, with the multiplayer peer id it picked.
//   200 {secret, host_name, ice_servers}   404 unknown or expired code
//   409 different game version             429 too many join attempts
export const Route = createFileRoute("/api/public-routes/game/invite-join")({
  server: {
    handlers: {
      POST: inviteHandler(async ({ request, context }) => {
        const parsed = joinInput.safeParse((await readJson(request)) ?? {});
        if (!parsed.success) return badRequest(parsed.error);
        const sr = context.getBase44().asServiceRole;
        const guest = await joinRoom(sr, parsed.data);
        return json(200, {
          ...guest,
          poll_interval: POLL_INTERVAL,
          ice_servers: await iceServers(secrets.get("CF_TURN_KEY_ID"), secrets.get("CF_TURN_API_TOKEN")),
        });
      }),
    },
  },
});
