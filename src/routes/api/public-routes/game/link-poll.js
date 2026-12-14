import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { normaliseCode, publicProfile, randomSecret, sha256 } from "@/lib/hub.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";

// Step 2: the game polls with the code and the secret from link-start. Once the player
// approved the code on /link, this hands out the game token exactly once.
//   202 {status:"pending"}  ->  keep polling
//   200 {status:"linked", token, player}
//   410 {status:"expired"}  ->  start again
const input = z.object({
  code: z.string().max(16),
  poll_secret: z.string().regex(/^[a-f0-9]{64}$/),
});

export const Route = createFileRoute("/api/public-routes/game/link-poll")({
  server: {
    handlers: {
      POST: async ({ request, context }) => {
        const parsed = input.safeParse((await readJson(request)) ?? {});
        if (!parsed.success) return badRequest(parsed.error);
        const code = normaliseCode(parsed.data.code);
        if (!code) return json(404, { status: "unknown" });
        const sr = context.getBase44().asServiceRole;
        const page = await sr.entities.GameLink.filter(
          { code, poll_hash: await sha256(parsed.data.poll_secret) },
          { limit: 1 },
        );
        const link = page.items?.[0];
        if (!link) return json(404, { status: "unknown" });
        if (link.status === "approved") {
          const token = randomSecret();
          await sr.entities.GameLink.update(link.id, {
            status: "claimed",
            token_hash: await sha256(token),
            poll_hash: "",
            last_used_at: new Date().toISOString(),
          });
          const profile = await sr.entities.PlayerProfile.get(link.player_id).catch(() => null);
          return json(200, { status: "linked", token, player: publicProfile(profile) });
        }
        if (link.status !== "pending" || Date.parse(link.expires_at) < Date.now()) {
          return json(410, { status: "expired" });
        }
        return json(202, { status: "pending" });
      },
    },
  },
});
