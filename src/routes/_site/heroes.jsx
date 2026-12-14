import { createFileRoute, Link } from "@tanstack/react-router";
import { getHeroStats } from "@/lib/server-fns";
import { CLASS_INFO } from "@/lib/game/heroes";
import { FOCUS } from "@/components/lobby/styles";
import { Empty, HeroTag, MUTED, PageHead, RULE } from "@/components/hub/ui";
import { fmtDec, fmtNum, fmtPct, heroOf, kd } from "@/components/hub/format";

const SCOPES = [
  { id: "humans", label: "Players only" },
  { id: "all", label: "Players and bots" },
];

export const Route = createFileRoute("/_site/heroes")({
  head: () => ({ meta: [{ title: "Hero stats · Prism Strike" }] }),
  validateSearch: (search) => ({ scope: search.scope === "all" ? "all" : "humans" }),
  loaderDeps: ({ search }) => ({ scope: search.scope }),
  loader: ({ deps }) => getHeroStats({ data: { scope: deps.scope } }),
  component: HeroStatsPage,
});

/** Win rate bar centred on 50%: violet above, pink below. */
function WinBar({ rate, games }) {
  const off = Math.max(-0.5, Math.min(0.5, rate - 0.5));
  return (
    <div className="relative h-2 w-full bg-[#1A1430]/10">
      <span className="absolute left-1/2 top-[-3px] h-[14px] w-px bg-[#1A1430]/50" />
      {games > 0 && (
        <span
          className="absolute top-0 h-2"
          style={{
            left: off >= 0 ? "50%" : `${(0.5 + off) * 100}%`,
            width: `${Math.abs(off) * 100}%`,
            background: off >= 0 ? "#6D4BFF" : "#FF8FB1",
          }}
        />
      )}
    </div>
  );
}

function HeroStatsPage() {
  const { scope, heroes } = Route.useLoaderData();
  const total = heroes.reduce((n, h) => n + h.games, 0);

  return (
    <>
      <PageHead cap="Balance" title="Hero stats">
        Per-hero results from every recorded match: pick share, win rate and averages per match. With bots
        included you see how each kit performs in any hands; players only shows how people actually play them.
      </PageHead>

      <div className="mt-6 flex flex-wrap items-center justify-between gap-3">
        <div className="flex gap-1.5">
          {SCOPES.map((s) => (
            <Link
              key={s.id}
              to="/heroes"
              search={{ scope: s.id }}
              className={`border px-4 py-[9px] text-[11px] font-semibold uppercase tracking-[0.16em] transition-colors ${FOCUS} ${
                s.id === scope ? "border-[#1A1430] bg-[#1A1430] text-[#F4F2FF]" : "border-transparent text-[#5a5278] hover:text-[#1A1430]"
              }`}
            >
              {s.label}
            </Link>
          ))}
        </div>
        <span className={`text-[12px] ${MUTED}`}>{fmtNum(total)} hero picks</span>
      </div>

      {total === 0 ? (
        <Empty title="No matches recorded yet">Hero stats fill in as linked players finish matches.</Empty>
      ) : (
        <div className="mt-6 overflow-x-auto">
          <table className="w-full min-w-[820px] border-collapse text-left text-[13px]">
            <thead>
              <tr className="border-b border-[#1A1430] text-[10px] uppercase tracking-[0.18em] text-[#6D4BFF]">
                <th className="py-3 font-semibold">Hero</th>
                <th className="py-3 font-semibold">Class</th>
                <th className="py-3 text-right font-semibold">Picks</th>
                <th className="w-[200px] px-4 py-3 font-semibold">Win rate</th>
                <th className="py-3 text-right font-semibold">Elims</th>
                <th className="py-3 text-right font-semibold">Deaths</th>
                <th className="py-3 text-right font-semibold">K / D</th>
                <th className="py-3 text-right font-semibold">Damage</th>
                <th className="py-3 text-right font-semibold">Healing</th>
              </tr>
            </thead>
            <tbody>
              {heroes.map((h) => {
                const hero = heroOf(h.hero);
                return (
                  <tr key={h.hero} className={`border-b ${RULE}`}>
                    <td className="py-3.5"><HeroTag id={h.hero} size="md" /></td>
                    <td className={`py-3.5 ${MUTED}`}>{CLASS_INFO[hero.className]?.name}</td>
                    <td className="py-3.5 text-right tabular-nums">
                      {fmtNum(h.games)} <span className={MUTED}>· {fmtPct(h.pick_rate)}</span>
                    </td>
                    <td className="px-4 py-3.5">
                      <div className="flex items-center gap-3">
                        <WinBar rate={h.win_rate} games={h.games} />
                        <span className="w-10 text-right tabular-nums">{h.games ? fmtPct(h.win_rate) : "—"}</span>
                      </div>
                    </td>
                    <td className="py-3.5 text-right tabular-nums">{fmtDec(h.avg_kills)}</td>
                    <td className="py-3.5 text-right tabular-nums">{fmtDec(h.avg_deaths)}</td>
                    <td className="py-3.5 text-right tabular-nums">{kd(h.avg_kills, h.avg_deaths)}</td>
                    <td className="py-3.5 text-right tabular-nums">{fmtNum(h.avg_damage)}</td>
                    <td className="py-3.5 text-right tabular-nums">{fmtNum(h.avg_healing)}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
          <p className={`mt-3 text-[11px] ${MUTED}`}>Elims, deaths, damage and healing are averages per match.</p>
        </div>
      )}
    </>
  );
}
