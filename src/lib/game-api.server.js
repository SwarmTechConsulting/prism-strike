// Small helpers for the game's HTTP API (src/routes/api/public-routes/game/*).
const MAX_BODY = 64 * 1024;

/** Parses a JSON body of at most 64 KB; returns undefined when it is missing, too big or not JSON. */
export async function readJson(request) {
  const text = await request.text();
  if (!text || text.length > MAX_BODY) return undefined;
  try {
    return JSON.parse(text);
  } catch {
    return undefined;
  }
}

export const json = (status, body) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } });

export const badRequest = (zodError) =>
  json(400, {
    error: "Invalid request",
    issues: zodError?.issues?.slice(0, 5).map((i) => `${i.path.join(".")}: ${i.message}`),
  });
