import { createFileRoute, notFound } from "@tanstack/react-router";
import { getMatch } from "@/lib/server-fns";
import { HeroTag, MUTED, PageHead, PlayerLink, RULE } from "@/components/hub/ui";
import { fmtDate, fmtDuration, fmtNum, mapName, modeName } from "@/components/hub/format";

export const Route = createFileRoute("/_site/matches/$matchId")({
  loader: async ({ params }) => {
    const match = await getMatch({ data: { matchId: params.matchId } });
    if (!match) throw notFound();
    return match;
  },
  head: ({ loaderData }) => ({
    meta: [{ title: loaderData ? `${modeName(loaderData.mode)} · ${mapName(loaderData.map)} · Prism Strike` : "Match · Prism Strike" }],
  }),
  component: MatchPage,
});

const TEAM = {
  blue: { name: "Blue team", color: "#4f6bff" },
  red: { name: "Red team", color: "#ff5c8a" },
};

function MatchPage() {
  const m = Route.useLoaderData();
  const outcome = m.winner === "draw" ? "Draw" : `${TEAM[m.winner].name} wins`;

  return (
    <>
      <PageHead cap={`${modeName(m.mode)} · ${mapName(m.map)}`} title={outcome}>
        <span className="font-display text-[28px] tabular-nums">
          <span style={{ color: TEAM.blue.color }}>{m.score_blue}</span>
          <span className="text-[#8a82a8]"> : </span>
          <span style={{ color: TEAM.red.color }}>{m.score_red}</span>
        </span>
        <span className="ml-4">
          {fmtDate(m.ended_at)} · {fmtDuration(m.duration_s)} · {m.online ? `Online, ${m.human_count} players` : "Vs bots"}
          {m.game_version && ` · v${m.game_version}`}
        </span>
      </PageHead>

      <div className="mt-8 grid gap-10 lg:grid-cols-2">
        {["blue", "red"].map((team) => {
          const rows = m.players.filter((p) => p.team === team).sort((a, b) => b.kills - a.kills || b.damage - a.damage);
          return (
            <section key={team}>
              <h2 className="flex items-center gap-3 border-b border-[#1A1430] pb-3 font-display text-[26px]">
                <span className="h-3 w-3" style={{ background: TEAM[team].color }} />
                {TEAM[team].name}
                {m.winner === team && <span className="text-[10px] font-semibold uppercase tracking-[0.18em] text-[#6D4BFF]">Winner</span>}
              </h2>
              <table className="w-full border-collapse text-left text-[13px]">
                <thead>
                  <tr className="text-[10px] uppercase tracking-[0.16em] text-[#6D4BFF]">
                    <th className="py-2 font-semibold">Player</th>
                    <th className="py-2 font-semibold">Hero</th>
                    <th className="py-2 text-right font-semibold">K / D</th>
                    <th className="py-2 text-right font-semibold">Damage</th>
                    <th className="py-2 text-right font-semibold">Healing</th>
                  </tr>
                </thead>
                <tbody>
                  {rows.map((p, i) => (
                    <tr key={i} className={`border-t ${RULE}`}>
                      <td className="py-2.5">
                        <PlayerLink id={p.player_id} name={p.name} className="font-display text-[15px]" />
                        {p.bot && <span className={`ml-2 text-[10px] uppercase tracking-[0.12em] ${MUTED}`}>Bot</span>}
                        {p.mvp && <span className="ml-2 text-[10px] font-semibold uppercase tracking-[0.12em] text-[#b7791f]">MVP</span>}
                      </td>
                      <td className="py-2.5"><HeroTag id={p.hero} /></td>
                      <td className="py-2.5 text-right tabular-nums">{p.kills} / {p.deaths}</td>
                      <td className="py-2.5 text-right tabular-nums">{fmtNum(p.damage)}</td>
                      <td className={`py-2.5 text-right tabular-nums ${MUTED}`}>{fmtNum(p.healing)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </section>
          );
        })}
      </div>
    </>
  );
}
