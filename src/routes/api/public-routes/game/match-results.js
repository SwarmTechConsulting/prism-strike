import { createFileRoute } from "@tanstack/react-router";
import { verifyCaller } from "@/lib/auth-middleware";
import { HubError, ingestMatch, matchReportSchema, verifyGameToken } from "@/lib/hub.server";
import { badRequest, json, readJson } from "@/lib/game-api.server";

// The host of a match (or the solo player) reports it once, with its own game token.
// Body: schema prismstrike.match/1 (godot/docs/hub-api.md). Unknown fields are ignored.
//   200 {ok, match_id, credited: [player ids]}   409 already recorded (treat as success)
export const Route = createFileRoute("/api/public-routes/game/match-results")({
  server: {
    middleware: [verifyCaller(verifyGameToken)],
    handlers: {
      POST: async ({ request, context }) => {
        const parsed = matchReportSchema.safeParse(await readJson(request));
        if (!parsed.success) return badRequest(parsed.error);
        try {
          const result = await ingestMatch(
            context.getBase44().asServiceRole,
            parsed.data,
            context.caller.playerId,
          );
          return json(200, { ok: true, ...result });
        } catch (error) {
          if (error instanceof HubError) return json(error.status, { error: error.message });
          throw error;
        }
      },
    },
  },
});
