import { createFileRoute } from "@tanstack/react-router";
import { resolveCaller, send, sendInput } from "@/lib/invite.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";
import { inviteHandler } from "@/lib/invite-route.server";

// Passes WebRTC connection messages (offer, answer, ICE candidates) to the other side.
// The host names the guest with peer_id; a guest always writes to the host.
export const Route = createFileRoute("/api/public-routes/game/invite-send")({
  server: {
    handlers: {
      POST: inviteHandler(async ({ request, context }) => {
        const parsed = sendInput.safeParse((await readJson(request)) ?? {});
        if (!parsed.success) return badRequest(parsed.error);
        const sr = context.getBase44().asServiceRole;
        const caller = await resolveCaller(sr, parsed.data.code, parsed.data.secret);
        return json(200, await send(sr, caller, parsed.data));
      }),
    },
  },
});
