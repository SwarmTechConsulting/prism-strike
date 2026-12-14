// Server-only hub logic shared by the game's server routes (src/routes/api/public-routes/game/*)
// and the hub pages' server functions (src/lib/server-fns.js).
//
// The PC game links to a hub account with a device code: the game asks for a code, the
// player approves it on /link while signed in, and the game polls until it receives a
// private game token. Only SHA-256 hashes of the token and poll secret are stored.
// The host of each match (or the solo player) then POSTs one match report
// (schema prismstrike.match/1, see godot/docs/hub-api.md) with that token.
import { z } from "zod";
import { CLASS_INFO, HEROES } from "@/lib/game/heroes";
import { levelForXp } from "@/lib/levels";

export const LINK_TTL_SECONDS = 600;
const TOKEN_TOUCH_MS = 60 * 60 * 1000;
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

// ------------------------------------------------------------------ crypto helpers
const toHex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");

export async function sha256(text) {
  return toHex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
}

export function randomSecret(bytes = 32) {
  return toHex(crypto.getRandomValues(new Uint8Array(bytes)));
}

export function newLinkCode() {
  const raw = crypto.getRandomValues(new Uint8Array(8));
  // 32 symbols: the low 5 bits of each random byte pick one uniformly.
  const chars = [...raw].map((b) => CODE_ALPHABET[b & 31]).join("");
  return `${chars.slice(0, 4)}-${chars.slice(4)}`;
}

export const normaliseCode = (code) => {
  const clean = String(code || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
  return clean.length === 8 ? `${clean.slice(0, 4)}-${clean.slice(4)}` : "";
};

const isoNow = () => new Date().toISOString();

// ------------------------------------------------------------------ profiles
export const PUBLIC_PROFILE_FIELDS = [
  "id",
  "display_name",
  "level",
  "xp",
  "matches_played",
  "wins",
  "losses",
  "draws",
  "kills",
  "deaths",
  "damage_dealt",
  "healing_done",
  "ultimates_used",
  "mvps",
  "best_kills",
  "last_played_at",
];

export const publicProfile = (p) =>
  p ? Object.fromEntries(PUBLIC_PROFILE_FIELDS.map((k) => [k, p[k] ?? (k === "level" ? 1 : 0)])) : null;

const defaultName = (user) => {
  const first = String(user.full_name || "").trim().split(/\s+/)[0];
  return (first || `Operative-${String(user.id).slice(-4).toUpperCase()}`).slice(0, 24);
};

/** The signed-in user's PlayerProfile, created on first use. `sr` is the service-role client. */
export async function ensureProfile(sr, user) {
  const page = await sr.entities.PlayerProfile.filter({ user_id: user.id }, { limit: 1 });
  const existing = page.items?.[0];
  if (existing) return existing;
  return sr.entities.PlayerProfile.create({ user_id: user.id, display_name: defaultName(user), level: 1, xp: 0 });
}

export const displayNameSchema = z
  .string()
  .trim()
  .min(2, "At least 2 characters")
  .max(24, "At most 24 characters")
  .regex(/^[\p{L}\p{N} _.-]+$/u, "Letters, numbers, spaces, dots, dashes and underscores only");

// ------------------------------------------------------------------ game token
/**
 * For verifyCaller(): checks `Authorization: Bearer <game token>` and returns
 * { link, playerId, userId }, or null (the middleware answers 401).
 */
export async function verifyGameToken({ request, context }) {
  const header = request.headers.get("authorization") || "";
  const match = header.match(/^Bearer\s+([a-f0-9]{64})$/i);
  if (!match) return null;
  const sr = context.getBase44().asServiceRole;
  const page = await sr.entities.GameLink.filter(
    { token_hash: await sha256(match[1].toLowerCase()), status: "claimed" },
    { limit: 1 },
  );
  const link = page.items?.[0];
  if (!link?.player_id) return null;
  const last = Date.parse(link.last_used_at || 0) || 0;
  if (Date.now() - last > TOKEN_TOUCH_MS) {
    await sr.entities.GameLink.update(link.id, { last_used_at: isoNow() }).catch(() => {});
  }
  return { link, playerId: link.player_id, userId: link.user_id };
}

// ------------------------------------------------------------------ match reports
const count = z.coerce.number().finite().min(0).max(10_000_000).catch(0);
const shortText = (max) => z.string().trim().max(max);

const reportPlayer = z.object({
  slot: z.coerce.number().int().min(0).max(63).optional().catch(undefined),
  name: shortText(32).catch("Player"),
  team: z.enum(["blue", "red"]),
  hero: shortText(32),
  role: shortText(16).optional().catch(undefined),
  bot: z.boolean().optional(),
  is_bot: z.boolean().optional(),
  hub_id: z.string().max(64).nullable().optional().catch(null),
  kills: count,
  deaths: count,
  damage: count,
  damage_dealt: count,
  healing: count,
  healing_done: count,
  ultimates: count,
  ultimates_used: count,
  headshot_kills: count,
  damage_taken: count,
  mvp: z.boolean().optional().catch(false),
});

export const matchReportSchema = z.object({
  schema: z.string().max(40).regex(/^prismstrike\.match(_result)?\/1$/, "Unsupported schema"),
  match_id: z.string().min(8).max(64).regex(/^[A-Za-z0-9_-]+$/),
  game_version: shortText(24).catch(""),
  platform: shortText(24).catch(""),
  online: z.boolean().catch(false),
  mode: shortText(32),
  map: shortText(48).catch(""),
  started_at: z.string().max(40).optional().catch(undefined),
  ended_at: z.string().max(40).optional().catch(undefined),
  duration_s: z.coerce.number().finite().min(0).max(36_000).catch(0),
  score: z.object({ blue: count, red: count }),
  winner: z.enum(["blue", "red", "draw"]),
  players: z.array(reportPlayer).min(1).max(12),
});

const validDate = (value) => {
  const t = Date.parse(value || "");
  return Number.isFinite(t) ? new Date(t).toISOString() : undefined;
};

const roleOf = (heroId, given) => {
  if (given && CLASS_INFO[given]) return given;
  return HEROES.find((h) => h.id === heroId)?.className || given || "";
};

export const xpForLine = (line) =>
  Math.round(
    80 +
      line.kills * 24 +
      (line.result === "win" ? 110 : 0) +
      line.damage / 22 +
      line.healing / 30 +
      (line.mvp ? 60 : 0),
  );

class HubError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
export { HubError };

/**
 * Stores one match report and credits the career of every linked player in it.
 * `reporterId` is the PlayerProfile id the game token belongs to; the reporter must be one
 * of the human players. Returns { match_id, credited } or throws HubError (409 duplicate).
 */
export async function ingestMatch(sr, report, reporterId) {
  const existing = await sr.entities.GameMatch.filter({ match_id: report.match_id }, { limit: 1 });
  if (existing.items?.length) throw new HubError(409, "Match already recorded");

  const lines = report.players.map((p) => {
    const bot = Boolean(p.bot ?? p.is_bot ?? false);
    const result = report.winner === "draw" ? "draw" : report.winner === p.team ? "win" : "loss";
    return {
      bot,
      hub_id: bot ? "" : String(p.hub_id || ""),
      name: p.name || "Player",
      team: p.team,
      hero: p.hero,
      role: roleOf(p.hero, p.role),
      result,
      kills: p.kills || 0,
      deaths: p.deaths || 0,
      damage: Math.round(p.damage || p.damage_dealt || 0),
      healing: Math.round(p.healing || p.healing_done || 0),
      ultimates: p.ultimates || p.ultimates_used || 0,
      headshot_kills: p.headshot_kills || 0,
      damage_taken: Math.round(p.damage_taken || 0),
      mvp: Boolean(p.mvp),
    };
  });

  if (!lines.some((l) => !l.bot && l.hub_id === reporterId)) {
    throw new HubError(403, "The reporting player is not in this match");
  }

  // Only hub ids that are real profiles are credited, each once.
  const claimed = [...new Set(lines.filter((l) => l.hub_id).map((l) => l.hub_id))];
  const profiles = new Map();
  await Promise.all(
    claimed.map(async (id) => {
      const p = await sr.entities.PlayerProfile.get(id).catch(() => null);
      if (p) profiles.set(id, p);
    }),
  );
  const seen = new Set();
  for (const l of lines) {
    if (!profiles.has(l.hub_id) || seen.has(l.hub_id)) l.hub_id = "";
    else seen.add(l.hub_id);
  }

  const playedAt = validDate(report.ended_at) || isoNow();
  await sr.entities.GameMatch.create({
    match_id: report.match_id,
    schema: report.schema,
    game_version: report.game_version,
    platform: report.platform,
    mode: report.mode,
    map: report.map,
    online: report.online,
    started_at: validDate(report.started_at),
    ended_at: playedAt,
    duration_s: Math.round(report.duration_s),
    winner: report.winner,
    score_blue: report.score.blue,
    score_red: report.score.red,
    reporter_player_id: reporterId,
    human_count: lines.filter((l) => !l.bot).length,
    players: lines.map((l) => ({
      name: l.name,
      team: l.team,
      hero: l.hero,
      bot: l.bot,
      player_id: l.hub_id,
      kills: l.kills,
      deaths: l.deaths,
      damage: l.damage,
      healing: l.healing,
      mvp: l.mvp,
    })),
  });

  await sr.entities.MatchPlayer.bulkCreate(
    lines.map((l) => ({
      match_id: report.match_id,
      player_id: l.hub_id,
      name: l.name,
      team: l.team,
      hero: l.hero,
      role: l.role,
      is_bot: l.bot,
      result: l.result,
      kills: l.kills,
      deaths: l.deaths,
      damage: l.damage,
      healing: l.healing,
      ultimates: l.ultimates,
      headshot_kills: l.headshot_kills,
      damage_taken: l.damage_taken,
      mvp: l.mvp,
      mode: report.mode,
      map: report.map,
      online: report.online,
      game_version: report.game_version,
      played_at: playedAt,
    })),
  );

  const credited = [];
  for (const l of lines) {
    const p = profiles.get(l.hub_id);
    if (!p) continue;
    const xp = (p.xp || 0) + xpForLine(l);
    await sr.entities.PlayerProfile.update(p.id, {
      xp,
      level: levelForXp(xp),
      matches_played: (p.matches_played || 0) + 1,
      wins: (p.wins || 0) + (l.result === "win" ? 1 : 0),
      losses: (p.losses || 0) + (l.result === "loss" ? 1 : 0),
      draws: (p.draws || 0) + (l.result === "draw" ? 1 : 0),
      kills: (p.kills || 0) + l.kills,
      deaths: (p.deaths || 0) + l.deaths,
      damage_dealt: (p.damage_dealt || 0) + l.damage,
      healing_done: (p.healing_done || 0) + l.healing,
      ultimates_used: (p.ultimates_used || 0) + l.ultimates,
      mvps: (p.mvps || 0) + (l.mvp ? 1 : 0),
      best_kills: Math.max(p.best_kills || 0, l.kills),
      last_played_at: playedAt,
    });
    credited.push(p.id);
  }
  return { match_id: report.match_id, credited };
}

// ------------------------------------------------------------------ hero stats
/** Rows of MatchPlayer.aggregate grouped by hero and result -> one summary per hero. */
export function summariseHeroRows(rows) {
  const byHero = new Map();
  let total = 0;
  for (const r of rows) {
    const h = byHero.get(r.hero) || { hero: r.hero, games: 0, wins: 0, kills: 0, deaths: 0, damage: 0, healing: 0 };
    h.games += r.count || 0;
    if (r.result === "win") h.wins += r.count || 0;
    h.kills += r.sum_kills || 0;
    h.deaths += r.sum_deaths || 0;
    h.damage += r.sum_damage || 0;
    h.healing += r.sum_healing || 0;
    total += r.count || 0;
    byHero.set(r.hero, h);
  }
  return HEROES.map((hero) => {
    const h = byHero.get(hero.id) || { hero: hero.id, games: 0, wins: 0, kills: 0, deaths: 0, damage: 0, healing: 0 };
    const g = h.games || 1;
    return {
      hero: hero.id,
      games: h.games,
      pick_rate: total ? h.games / total : 0,
      win_rate: h.games ? h.wins / h.games : 0,
      avg_kills: h.kills / g,
      avg_deaths: h.deaths / g,
      avg_damage: h.damage / g,
      avg_healing: h.healing / g,
    };
  });
}

export const HERO_AGGREGATE = {
  groupBy: ["hero", "result"],
  sum: ["kills", "deaths", "damage", "healing"],
};
