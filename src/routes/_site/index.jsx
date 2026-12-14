import { useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { HEROES, heroesByClass } from "@/lib/game/heroes";
import { getHubHome } from "@/lib/server-fns";
import { Image } from "@/components/ui/image";
import HeroDetailDialog from "@/components/game/HeroDetailDialog";
import RosterSection from "@/components/lobby/RosterSection";
import ClassFootnotes from "@/components/lobby/ClassFootnotes";
import { ART, CAP } from "@/components/lobby/styles";
import { BTN_LINE, BTN_SOLID, Empty, MUTED, PlayerLink, RULE, SectionHead } from "@/components/hub/ui";
import { fmtDate, fmtDuration, fmtNum, heroOf, mapName, modeName } from "@/components/hub/format";

export const Route = createFileRoute("/_site/")({
  head: () => ({
    meta: [
      { title: "Prism Strike · 3v3 Hero Arena" },
      {
        name: "description",
        content:
          "A bright, fast 3v3 hero shooter for PC. Download the game, link your account, and climb the leaderboards.",
      },
    ],
  }),
  loader: () => getHubHome(),
  component: HomePage,
});

const STEPS = [
  ["Download", "Grab the Linux, Windows or Mac build. No installer: unzip and run."],
  ["Link", "Press Link account on the title screen and approve the code here, once per PC."],
  ["Play", "Every match you play or host lands in your career, the leaderboards and the hero stats."],
];

function HomePage() {
  const { recent, top, totals } = Route.useLoaderData();
  const [heroId, setHeroId] = useState("bulwark");
  const [classFilter, setClassFilter] = useState("all");
  const [detail, setDetail] = useState(null);
  const roster = classFilter === "all" ? HEROES : heroesByClass(classFilter);

  return (
    <>
      <section className="dusk-up pt-16 text-center">
        <span className={`${CAP} text-[#6D4BFF]`}>Season one · PC alpha</span>
        <h1 className="mx-auto mt-[26px] max-w-[1000px] font-display text-[42px] leading-[1.02] tracking-[-0.025em] sm:text-[64px] lg:text-[92px]">
          Six heroes, three classes,
          <br />
          one arena.
        </h1>
        <p className="mx-auto mt-[26px] max-w-[620px] text-[15px] leading-[1.7] text-[#4a4268]">
          A three versus three hero shooter. Host a match for your friends, let bots fill the empty slots, and
          keep your career here: stats, match history and leaderboards.
        </p>
        <div className="mt-[30px] flex flex-wrap items-center justify-center gap-4">
          <Link to="/download" className={BTN_SOLID}>
            Download for PC
          </Link>
          <Link to="/leaderboards" className={BTN_LINE}>
            Leaderboards
          </Link>
        </div>
        <p className="mt-4 text-[11px] uppercase tracking-[0.14em] text-[#6a6288]">
          Linux · Windows · macOS · {fmtNum(totals.matches)} matches recorded · {fmtNum(totals.players)} ranked players
        </p>

        <div className={`relative mt-11 h-[240px] border ${RULE} sm:h-[380px]`} style={{ animation: "dusk-up 1.2s 0.3s ease-out both" }}>
          <Image src={ART.banner} alt="Arena at dusk with long violet light" className="h-full w-full" />
        </div>
      </section>

      <section className={`grid border-b ${RULE} sm:grid-cols-3`}>
        {STEPS.map(([title, text], i) => (
          <div key={title} className={`border-r ${RULE} px-5 py-6 text-left last:border-r-0`}>
            <b className="block text-[10px] font-semibold uppercase tracking-[0.2em] text-[#6D4BFF]">
              {String(i + 1).padStart(2, "0")} · {title}
            </b>
            <p className={`mt-2 text-[13px] leading-[1.6] ${MUTED}`}>{text}</p>
          </div>
        ))}
      </section>

      <section className="grid gap-12 pt-16 lg:grid-cols-[1fr_1.4fr]">
        <div>
          <SectionHead title="Top operatives" right={<Link to="/leaderboards" className={`${CAP} text-[#6D4BFF]`}>All</Link>} />
          {top.length === 0 ? (
            <Empty title="No ranked players yet">Link the game and finish a match to open the board.</Empty>
          ) : (
            <ol>
              {top.map((p, i) => (
                <li key={p.id} className={`grid grid-cols-[36px_1fr_auto] items-center gap-3 border-b ${RULE} py-3`}>
                  <span className="font-display text-[22px] text-[#6D4BFF]">{i + 1}</span>
                  <PlayerLink id={p.id} name={p.display_name} className="truncate font-display text-[18px]" />
                  <span className={`text-[12px] tabular-nums ${MUTED}`}>
                    Lv {p.level} · {fmtNum(p.wins)}W
                  </span>
                </li>
              ))}
            </ol>
          )}
        </div>
        <div>
          <SectionHead title="Latest matches" />
          {recent.length === 0 ? (
            <Empty title="No matches recorded yet">Matches appear here as soon as a linked host finishes one.</Empty>
          ) : (
            <ul>
              {recent.map((m) => (
                <li key={m.match_id} className={`border-b ${RULE}`}>
                  <Link
                    to="/matches/$matchId"
                    params={{ matchId: m.match_id }}
                    className="grid grid-cols-[1fr_auto] items-center gap-3 py-3 transition-colors hover:bg-white/45"
                  >
                    <span className="min-w-0">
                      <span className="block truncate font-display text-[17px]">
                        {modeName(m.mode)} · {mapName(m.map)}
                      </span>
                      <span className={`block truncate text-[12px] ${MUTED}`}>
                        {m.players.filter((p) => !p.bot).map((p) => p.name).join(", ") || "Bots only"}
                        {" · "}
                        {fmtDate(m.ended_at)} · {fmtDuration(m.duration_s)}
                      </span>
                    </span>
                    <span className="flex items-center gap-3">
                      <span className="hidden gap-1 sm:flex">
                        {m.players.slice(0, 6).map((p, i) => (
                          <HeroDotOnly key={i} id={p.hero} />
                        ))}
                      </span>
                      <span className="font-display text-[20px] tabular-nums">
                        <span className="text-[#4f6bff]">{m.score_blue}</span>
                        <span className="text-[#8a82a8]"> : </span>
                        <span className="text-[#ff5c8a]">{m.score_red}</span>
                      </span>
                    </span>
                  </Link>
                </li>
              ))}
            </ul>
          )}
        </div>
      </section>

      <RosterSection
        roster={roster}
        heroId={heroId}
        classFilter={classFilter}
        onFilter={setClassFilter}
        onSelect={setHeroId}
        onDossier={setDetail}
      />
      <ClassFootnotes />

      <HeroDetailDialog
        hero={detail}
        open={Boolean(detail)}
        onOpenChange={(open) => !open && setDetail(null)}
        onSelect={setHeroId}
      />
    </>
  );
}

function HeroDotOnly({ id }) {
  const hero = heroOf(id);
  return <span title={hero.callsign} className="h-2.5 w-2.5 rounded-full" style={{ background: hero.color }} />;
}
