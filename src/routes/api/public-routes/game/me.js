import { createFileRoute } from "@tanstack/react-router";
import { verifyCaller } from "@/lib/auth-middleware";
import { publicProfile, verifyGameToken } from "@/lib/hub.server";
import { json } from "@/lib/game-api.server";

// The linked player's hub profile, so the game can show "Signed in as …". Bearer game token.
export const Route = createFileRoute("/api/public-routes/game/me")({
  server: {
    middleware: [verifyCaller(verifyGameToken)],
    handlers: {
      GET: async ({ context }) => {
        const sr = context.getBase44().asServiceRole;
        const profile = await sr.entities.PlayerProfile.get(context.caller.playerId).catch(() => null);
        if (!profile) return json(401, { error: "Unauthorized" });
        return json(200, { player: publicProfile(profile) });
      },
    },
  },
});
