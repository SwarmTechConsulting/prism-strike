import { createFileRoute } from "@tanstack/react-router";
import { deleteRoom, pollInput, resolveCaller } from "@/lib/invite.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";
import { inviteHandler } from "@/lib/invite-route.server";

// The host stopped hosting: the code stops working at once (it would expire anyway).
export const Route = createFileRoute("/api/public-routes/game/invite-close")({
  server: {
    handlers: {
      POST: inviteHandler(async ({ request, context }) => {
        const parsed = pollInput.safeParse((await readJson(request)) ?? {});
        if (!parsed.success) return badRequest(parsed.error);
        const sr = context.getBase44().asServiceRole;
        const caller = await resolveCaller(sr, parsed.data.code, parsed.data.secret);
        if (caller.role === "host") await deleteRoom(sr, caller.room);
        return json(200, { ok: true });
      }),
    },
  },
});
