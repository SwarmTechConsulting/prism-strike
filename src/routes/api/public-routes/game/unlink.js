import { createFileRoute } from "@tanstack/react-router";
import { verifyCaller } from "@/lib/auth-middleware";
import { verifyGameToken } from "@/lib/hub.server";
import { json } from "@/lib/game-api.server";

// The game signs out: its token stops working. Bearer game token.
export const Route = createFileRoute("/api/public-routes/game/unlink")({
  server: {
    middleware: [verifyCaller(verifyGameToken)],
    handlers: {
      POST: async ({ context }) => {
        await context.getBase44().asServiceRole.entities.GameLink.update(context.caller.link.id, {
          status: "revoked",
          token_hash: "",
        });
        return json(200, { ok: true });
      },
    },
  },
});
