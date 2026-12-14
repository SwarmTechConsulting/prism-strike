import { createFileRoute } from "@tanstack/react-router";
import { secrets } from "base44:runtime";
import { POLL_INTERVAL, createInput, createRoom, iceServers } from "@/lib/invite.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";
import { inviteHandler } from "@/lib/invite-route.server";

// The host's game opens an invite room: returns the code to share, the host's secret
// and the ICE servers (STUN, plus TURN when configured). See godot/docs/invite-codes.md.
export const Route = createFileRoute("/api/public-routes/game/invite-create")({
  server: {
    handlers: {
      POST: inviteHandler(async ({ request, context }) => {
        const parsed = createInput.safeParse((await readJson(request)) ?? {});
        if (!parsed.success) return badRequest(parsed.error);
        const sr = context.getBase44().asServiceRole;
        const room = await createRoom(sr, parsed.data);
        return json(200, {
          ...room,
          poll_interval: POLL_INTERVAL,
          ice_servers: await iceServers(secrets.get("CF_TURN_KEY_ID"), secrets.get("CF_TURN_API_TOKEN")),
        });
      }),
    },
  },
});
