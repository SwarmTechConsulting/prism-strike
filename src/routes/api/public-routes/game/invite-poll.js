import { createFileRoute } from "@tanstack/react-router";
import { poll, pollInput, resolveCaller } from "@/lib/invite.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";
import { inviteHandler } from "@/lib/invite-route.server";

// Host: {role:"host", guests:[{peer_id, name, messages}]}. Guest: {role:"guest", messages}.
// Messages are cumulative; the game remembers how many it has handled. 410 once the room is gone.
export const Route = createFileRoute("/api/public-routes/game/invite-poll")({
  server: {
    handlers: {
      POST: inviteHandler(async ({ request, context }) => {
        const parsed = pollInput.safeParse((await readJson(request)) ?? {});
        if (!parsed.success) return badRequest(parsed.error);
        const sr = context.getBase44().asServiceRole;
        const caller = await resolveCaller(sr, parsed.data.code, parsed.data.secret);
        return json(200, await poll(sr, caller));
      }),
    },
  },
});
