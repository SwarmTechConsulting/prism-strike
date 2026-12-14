import { createFileRoute, Link } from "@tanstack/react-router";
import { getLeaderboard, LEADERBOARD_STATS } from "@/lib/server-fns";
import { FOCUS } from "@/components/lobby/styles";
import { Empty, MUTED, PageHead, PlayerLink, RULE } from "@/components/hub/ui";
import { fmtNum, fmtPct, kd, winRate } from "@/components/hub/format";

const STAT_LABEL = {
  xp: "Level",
  wins: "Wins",
  kills: "Eliminations",
  damage_dealt: "Damage",
  healing_done: "Healing",
  mvps: "MVPs",
};

export const Route = createFileRoute("/_site/leaderboards")({
  head: () => ({ meta: [{ title: "Leaderboards · Prism Strike" }] }),
  validateSearch: (search) => ({ stat: LEADERBOARD_STATS.includes(search.stat) ? search.stat : "xp" }),
  loaderDeps: ({ search }) => ({ stat: search.stat }),
  loader: ({ deps }) => getLeaderboard({ data: { stat: deps.stat } }),
  component: LeaderboardsPage,
});

function LeaderboardsPage() {
  const { stat, players } = Route.useLoaderData();
  const value = (p) => (stat === "xp" ? `Lv ${p.level}` : fmtNum(p[stat]));

  return (
    <>
      <PageHead cap="Season one" title="Leaderboards">
        Every linked player with at least one recorded match. Online and bot matches both count.
      </PageHead>

      <div className="mt-6 flex flex-wrap gap-1.5">
        {LEADERBOARD_STATS.map((s) => (
          <Link
            key={s}
            to="/leaderboards"
            search={{ stat: s }}
            className={`border px-4 py-[9px] text-[11px] font-semibold uppercase tracking-[0.16em] transition-colors ${FOCUS} ${
              s === stat ? "border-[#1A1430] bg-[#1A1430] text-[#F4F2FF]" : "border-transparent text-[#5a5278] hover:text-[#1A1430]"
            }`}
          >
            {STAT_LABEL[s]}
          </Link>
        ))}
      </div>

      {players.length === 0 ? (
        <Empty title="The board is empty">Link the PC game to your account and finish a match to take the first spot.</Empty>
      ) : (
        <div className="mt-6 overflow-x-auto">
          <table className="w-full min-w-[640px] border-collapse text-left text-[13px]">
            <thead>
              <tr className="border-b border-[#1A1430] text-[10px] uppercase tracking-[0.18em] text-[#6D4BFF]">
                <th className="w-12 py-3 font-semibold">#</th>
                <th className="py-3 font-semibold">Player</th>
                <th className="py-3 text-right font-semibold">{STAT_LABEL[stat]}</th>
                <th className="py-3 text-right font-semibold">Matches</th>
                <th className="py-3 text-right font-semibold">Win rate</th>
                <th className="py-3 text-right font-semibold">K / D</th>
              </tr>
            </thead>
            <tbody>
              {players.map((p, i) => (
                <tr key={p.id} className={`border-b ${RULE} transition-colors hover:bg-white/45`}>
                  <td className="py-3 font-display text-[20px] text-[#6D4BFF]">{i + 1}</td>
                  <td className="py-3">
                    <PlayerLink id={p.id} name={p.display_name} className="font-display text-[17px]" />
                  </td>
                  <td className="py-3 text-right font-display text-[17px] tabular-nums">{value(p)}</td>
                  <td className={`py-3 text-right tabular-nums ${MUTED}`}>{fmtNum(p.matches_played)}</td>
                  <td className={`py-3 text-right tabular-nums ${MUTED}`}>{fmtPct(winRate(p))}</td>
                  <td className={`py-3 text-right tabular-nums ${MUTED}`}>{kd(p.kills, p.deaths)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}
