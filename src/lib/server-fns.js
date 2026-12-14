// Server functions for the hub pages. Public reads run as the visitor (PlayerProfile,
// GameMatch and MatchPlayer are readable by anyone); anything personal or any write
// requires a signed-in caller and uses the service role only after checking ownership.
import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";
import { requireUser } from "@/lib/auth-middleware";
import {
  HERO_AGGREGATE,
  displayNameSchema,
  ensureProfile,
  normaliseCode,
  publicProfile,
  summariseHeroRows,
} from "@/lib/hub.server";

export const LEADERBOARD_STATS = ["xp", "wins", "kills", "damage_dealt", "healing_done", "mvps"];
const REPO = "SwarmTechConsulting/prism-strike";

const MATCH_LINE_FIELDS = [
  "match_id",
  "hero",
  "team",
  "result",
  "kills",
  "deaths",
  "damage",
  "healing",
  "mvp",
  "mode",
  "map",
  "online",
  "played_at",
];
const pickLine = (l) => Object.fromEntries(MATCH_LINE_FIELDS.map((k) => [k, l[k] ?? null]));

async function careerFor(base44, playerId) {
  const [history, heroes] = await Promise.all([
    base44.entities.MatchPlayer.filter({ player_id: playerId }, { sort: "-played_at", limit: 25 }),
    base44.entities.MatchPlayer.aggregate({ ...HERO_AGGREGATE, query: { player_id: playerId } }),
  ]);
  return {
    history: (history.items || []).map(pickLine),
    heroes: summariseHeroRows(heroes.rows || []).filter((h) => h.games > 0),
  };
}

// ------------------------------------------------------------------ public
export const getHubHome = createServerFn({ method: "GET" }).handler(async ({ context }) => {
  const base44 = context.getBase44();
  const [recent, top, matches, players] = await Promise.all([
    base44.entities.GameMatch.filter({}, { sort: "-ended_at", limit: 6 }),
    base44.entities.PlayerProfile.filter({ matches_played: { $gt: 0 } }, { sort: "-xp", limit: 5 }),
    base44.entities.GameMatch.count(),
    base44.entities.PlayerProfile.count({ matches_played: { $gt: 0 } }),
  ]);
  return {
    recent: (recent.items || []).map(summariseMatch),
    top: (top.items || []).map(publicProfile),
    totals: { matches, players },
  };
});

export const getLeaderboard = createServerFn({ method: "GET" })
  .validator(z.object({ stat: z.enum(LEADERBOARD_STATS).catch("xp") }))
  .handler(async ({ data, context }) => {
    const page = await context
      .getBase44()
      .entities.PlayerProfile.filter({ matches_played: { $gt: 0 } }, { sort: `-${data.stat}`, limit: 50 });
    return { stat: data.stat, players: (page.items || []).map(publicProfile) };
  });

export const getHeroStats = createServerFn({ method: "GET" })
  .validator(z.object({ scope: z.enum(["humans", "all"]).catch("humans") }))
  .handler(async ({ data, context }) => {
    const query = data.scope === "humans" ? { is_bot: false } : {};
    const { rows } = await context.getBase44().entities.MatchPlayer.aggregate({ ...HERO_AGGREGATE, query });
    return { scope: data.scope, heroes: summariseHeroRows(rows || []) };
  });

export const getPlayer = createServerFn({ method: "GET" })
  .validator(z.object({ id: z.string().min(1).max(64) }))
  .handler(async ({ data, context }) => {
    const base44 = context.getBase44();
    const profile = await base44.entities.PlayerProfile.get(data.id).catch((error) => {
      if (error?.status === 404) return null;
      throw error;
    });
    if (!profile) return null;
    return { profile: publicProfile(profile), ...(await careerFor(base44, profile.id)) };
  });

function summariseMatch(m) {
  return {
    match_id: m.match_id,
    mode: m.mode,
    map: m.map,
    online: Boolean(m.online),
    winner: m.winner,
    score_blue: m.score_blue || 0,
    score_red: m.score_red || 0,
    duration_s: m.duration_s || 0,
    ended_at: m.ended_at || m.created_date,
    game_version: m.game_version || "",
    human_count: m.human_count || 0,
    players: (m.players || []).map((p) => ({
      name: p.name,
      team: p.team,
      hero: p.hero,
      bot: Boolean(p.bot),
      player_id: p.player_id || "",
      kills: p.kills || 0,
      deaths: p.deaths || 0,
      damage: p.damage || 0,
      healing: p.healing || 0,
      mvp: Boolean(p.mvp),
    })),
  };
}

export const getMatch = createServerFn({ method: "GET" })
  .validator(z.object({ matchId: z.string().min(1).max(64) }))
  .handler(async ({ data, context }) => {
    const page = await context.getBase44().entities.GameMatch.filter({ match_id: data.matchId }, { limit: 1 });
    const m = page.items?.[0];
    return m ? summariseMatch(m) : null;
  });

/** The latest GitHub release of the PC game (built by .github/workflows/godot.yml on a v* tag). */
const RELEASE_FILES = ["PrismStrike-linux.zip", "PrismStrike-windows.zip", "PrismStrike-macos.zip"];

/**
 * The newest published release that has the game builds attached. A release whose
 * builds are still being made (CI takes ~15 minutes) is returned as `pending` so the
 * Download page can say so instead of linking to files that don't exist yet.
 */
export const getLatestRelease = createServerFn({ method: "GET" }).handler(async () => {
  try {
    const res = await fetch(`https://api.github.com/repos/${REPO}/releases?per_page=10`, {
      headers: { Accept: "application/vnd.github+json", "User-Agent": "prism-strike-hub" },
    });
    if (!res.ok) return null;
    const list = (await res.json()).filter((r) => !r.draft && !r.prerelease);
    const shape = (r) => ({
      tag: String(r.tag_name || ""),
      name: String(r.name || r.tag_name || ""),
      published_at: r.published_at || null,
      url: r.html_url,
      assets: (r.assets || [])
        .filter((a) => RELEASE_FILES.includes(a.name))
        .map((a) => ({ name: a.name, size: a.size, url: a.browser_download_url })),
    });
    const ready = list.find((r) => (r.assets || []).some((a) => RELEASE_FILES.includes(a.name)));
    const newest = list[0];
    return {
      release: ready ? shape(ready) : null,
      pending: newest && newest !== ready ? shape(newest) : null,
    };
  } catch {
    return null;
  }
});

// ------------------------------------------------------------------ signed in
export const getMyCareer = createServerFn({ method: "GET" })
  .middleware([requireUser])
  .handler(async ({ context }) => {
    const sr = context.getBase44().asServiceRole;
    const profile = await ensureProfile(sr, context.user);
    const [career, links] = await Promise.all([
      careerFor(sr, profile.id),
      sr.entities.GameLink.filter({ user_id: context.user.id, status: "claimed" }, { sort: "-last_used_at", limit: 20 }),
    ]);
    return {
      profile: publicProfile(profile),
      ...career,
      devices: (links.items || []).map((l) => ({
        id: l.id,
        device_name: l.device_name || "PrismStrike PC",
        platform: l.platform || "",
        linked_at: l.updated_date || l.created_date,
        last_used_at: l.last_used_at || null,
      })),
    };
  });

export const renameMe = createServerFn({ method: "POST" })
  .middleware([requireUser])
  .validator(z.object({ display_name: displayNameSchema }))
  .handler(async ({ data, context }) => {
    const sr = context.getBase44().asServiceRole;
    const profile = await ensureProfile(sr, context.user);
    await sr.entities.PlayerProfile.update(profile.id, { display_name: data.display_name });
    return { display_name: data.display_name };
  });

/** Approves a code the PC game showed; the game's next poll receives its token. */
export const approveGameLink = createServerFn({ method: "POST" })
  .middleware([requireUser])
  .validator(z.object({ code: z.string().max(16) }))
  .handler(async ({ data, context }) => {
    const code = normaliseCode(data.code);
    if (!code) return { ok: false, reason: "That code doesn't look right. It has 8 letters and numbers." };
    const sr = context.getBase44().asServiceRole;
    const page = await sr.entities.GameLink.filter({ code, status: "pending" }, { limit: 1 });
    const link = page.items?.[0];
    if (!link || Date.parse(link.expires_at) < Date.now()) {
      return { ok: false, reason: "That code has expired or was already used. Start linking again in the game." };
    }
    const profile = await ensureProfile(sr, context.user);
    await sr.entities.GameLink.update(link.id, {
      status: "approved",
      user_id: context.user.id,
      player_id: profile.id,
    });
    return { ok: true, device_name: link.device_name || "PrismStrike PC", display_name: profile.display_name };
  });

export const revokeDevice = createServerFn({ method: "POST" })
  .middleware([requireUser])
  .validator(z.object({ id: z.string().min(1).max(64) }))
  .handler(async ({ data, context }) => {
    const sr = context.getBase44().asServiceRole;
    const link = await sr.entities.GameLink.get(data.id).catch(() => null);
    if (!link || link.user_id !== context.user.id) return { ok: false };
    await sr.entities.GameLink.update(link.id, { status: "revoked", token_hash: "" });
    return { ok: true };
  });
