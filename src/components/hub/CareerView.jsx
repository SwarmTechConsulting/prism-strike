import { Link } from "@tanstack/react-router";
import { xpIntoLevel, XP_PER_LEVEL } from "@/lib/levels";
import { CLASS_INFO } from "@/lib/game/heroes";
import { Empty, HeroTag, MUTED, ResultChip, RULE, SectionHead, StatStrip } from "./ui";
import { fmtDate, fmtDec, fmtNum, fmtPct, heroOf, kd, mapName, modeName, winRate } from "./format";

/** Career numbers, hero breakdown and match history; shared by /profile and /players/$id. */
export default function CareerView({ profile, heroes, history, emptyHint }) {
  const into = xpIntoLevel(profile.xp);
  const main = heroes.slice().sort((a, b) => b.games - a.games)[0];
  const mainHero = main ? heroOf(main.hero) : null;

  return (
    <>
      <div className={`border-b ${RULE} py-5`}>
        <div className="flex items-center justify-between text-[10px] font-semibold uppercase tracking-[0.18em] text-[#6D4BFF]">
          <span>Level {profile.level}</span>
          <span className="tabular-nums">
            {fmtNum(into)} / {fmtNum(XP_PER_LEVEL)} XP
          </span>
        </div>
        <div className="mt-2 h-2 bg-[#1A1430]/10">
          <div className="h-full prism-gradient" style={{ width: `${(into / XP_PER_LEVEL) * 100}%` }} />
        </div>
      </div>

      <StatStrip
        items={[
          ["Record", `${fmtNum(profile.wins)}W · ${fmtNum(profile.losses)}L`, `${fmtPct(winRate(profile))} of ${fmtNum(profile.matches_played)} matches`],
          ["K / D", kd(profile.kills, profile.deaths), `${fmtNum(profile.kills)} elims · ${fmtNum(profile.deaths)} deaths`],
          ["Damage", fmtNum(profile.damage_dealt), `${fmtNum(profile.healing_done)} healing`],
          ["MVPs", fmtNum(profile.mvps), `Best match: ${fmtNum(profile.best_kills)} elims`],
        ]}
      />

      <section className="grid gap-12 pt-14 lg:grid-cols-[1fr_1.5fr]">
        <div>
          <SectionHead title="Heroes">{mainHero ? `Most played: ${mainHero.callsign}` : null}</SectionHead>
          {heroes.length === 0 ? (
            <Empty title="No heroes played yet">{emptyHint}</Empty>
          ) : (
            <ul>
              {heroes
                .slice()
                .sort((a, b) => b.games - a.games)
                .map((h) => (
                  <li key={h.hero} className={`grid grid-cols-[1fr_auto] items-center gap-2 border-b ${RULE} py-3`}>
                    <span>
                      <HeroTag id={h.hero} size="md" />
                      <span className={`ml-2 text-[11px] uppercase tracking-[0.12em] ${MUTED}`}>
                        {CLASS_INFO[heroOf(h.hero).className]?.name}
                      </span>
                    </span>
                    <span className={`text-right text-[12px] tabular-nums ${MUTED}`}>
                      {fmtNum(h.games)} played · {fmtPct(h.win_rate)} won
                      <br />
                      {fmtDec(h.avg_kills)} elims · {fmtNum(h.avg_damage)} dmg per match
                    </span>
                  </li>
                ))}
            </ul>
          )}
        </div>

        <div>
          <SectionHead title="Match history">{history.length ? `Last ${history.length} matches` : null}</SectionHead>
          {history.length === 0 ? (
            <Empty title="No matches recorded yet">{emptyHint}</Empty>
          ) : (
            <ul>
              {history.map((m) => (
                <li key={m.match_id} className={`border-b ${RULE}`}>
                  <Link
                    to="/matches/$matchId"
                    params={{ matchId: m.match_id }}
                    className="grid grid-cols-[46px_1fr_auto] items-center gap-4 py-3 transition-colors hover:bg-white/45"
                  >
                    <ResultChip result={m.result} />
                    <span className="min-w-0">
                      <HeroTag id={m.hero} />
                      {m.mvp && <span className="ml-2 text-[10px] font-semibold uppercase tracking-[0.14em] text-[#b7791f]">MVP</span>}
                      <span className={`block truncate text-[12px] ${MUTED}`}>
                        {modeName(m.mode)} · {mapName(m.map)} · {m.online ? "Online" : "Vs bots"} · {fmtDate(m.played_at)}
                      </span>
                    </span>
                    <span className="text-right text-[12px] tabular-nums">
                      {m.kills} / {m.deaths}
                      <span className={`block ${MUTED}`}>{fmtNum(m.damage)} dmg</span>
                    </span>
                  </Link>
                </li>
              ))}
            </ul>
          )}
        </div>
      </section>
    </>
  );
}
