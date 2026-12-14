import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { LINK_TTL_SECONDS, newLinkCode, randomSecret, sha256 } from "@/lib/hub.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";

// Step 1 of linking the PC game to a hub account. Anyone may call it (the game has no
// account yet); it only creates a short-lived pending link. The player approves the code
// on /link while signed in, and the game polls link-poll with the secret returned here.
const input = z.object({
  device_name: z.string().trim().max(48).optional().catch(undefined),
  platform: z.string().trim().max(24).optional().catch(undefined),
});

export const Route = createFileRoute("/api/public-routes/game/link-start")({
  server: {
    handlers: {
      POST: async ({ request, context }) => {
        const parsed = input.safeParse((await readJson(request)) ?? {});
        if (!parsed.success) return badRequest(parsed.error);
        const code = newLinkCode();
        const pollSecret = randomSecret();
        await context.getBase44().asServiceRole.entities.GameLink.create({
          code,
          poll_hash: await sha256(pollSecret),
          status: "pending",
          device_name: parsed.data.device_name || "PrismStrike PC",
          platform: parsed.data.platform || "",
          expires_at: new Date(Date.now() + LINK_TTL_SECONDS * 1000).toISOString(),
        });
        const origin = new URL(request.url).origin;
        return json(200, {
          code,
          poll_secret: pollSecret,
          verify_url: `${origin}/link?code=${code}`,
          expires_in: LINK_TTL_SECONDS,
          interval: 3,
        });
      },
    },
  },
});
