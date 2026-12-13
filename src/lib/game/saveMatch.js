import { base44 } from "@/api/base44Client";

export const levelForXp = (xp) => 1 + Math.floor((xp || 0) / 600);
export const xpIntoLevel = (xp) => (xp || 0) % 600;

export async function saveMatchResult(results) {
  const me = await base44.auth.me();
  const xpGain =
    80 + results.kills * 24 + (results.result === "win" ? 110 : 0) + Math.round(results.damage / 22);

  const page = await base44.entities.PlayerProfile.filter({ created_by_id: me.id }, { limit: 1 });
  const existing = page.items?.[0];

  const base = existing || {
    display_name: me.full_name || me.email?.split("@")[0] || "Operative",
    xp: 0,
    matches_played: 0,
    wins: 0,
    losses: 0,
    kills: 0,
    deaths: 0,
    damage_dealt: 0,
    ultimates_used: 0,
    best_streak: 0,
  };

  const xp = (base.xp || 0) + xpGain;
  const patch = {
    display_name: base.display_name,
    xp,
    level: levelForXp(xp),
    matches_played: (base.matches_played || 0) + 1,
    wins: (base.wins || 0) + (results.result === "win" ? 1 : 0),
    losses: (base.losses || 0) + (results.result === "loss" ? 1 : 0),
    kills: (base.kills || 0) + results.kills,
    deaths: (base.deaths || 0) + results.deaths,
    damage_dealt: (base.damage_dealt || 0) + results.damage,
    ultimates_used: (base.ultimates_used || 0) + results.ultimatesUsed,
    best_streak: Math.max(base.best_streak || 0, results.bestStreak || 0),
  };

  if (existing) await base44.entities.PlayerProfile.update(existing.id, patch);
  else await base44.entities.PlayerProfile.create(patch);

  await base44.entities.MatchRecord.create({
    mode: results.mode,
    mode_name: results.modeName,
    hero_id: results.heroId,
    hero_name: results.heroName,
    class_name: results.className,
    result: results.result,
    score_blue: results.scoreBlue,
    score_red: results.scoreRed,
    kills: results.kills,
    deaths: results.deaths,
    damage: results.damage,
    ultimates_used: results.ultimatesUsed,
    duration_seconds: results.durationSeconds,
    best_streak: results.bestStreak,
    mvp: results.mvp,
    scoreboard: results.scoreboard,
  });

  return { xpGain, level: levelForXp(xp) };
}