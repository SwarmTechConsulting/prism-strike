import { useEffect, useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { CLASS_INFO, HEROES } from "@/lib/game/heroes";
import { getHubHome } from "@/lib/server-fns";
import { useAuth } from "@/lib/AuthContext";
import HeroDetailDialog from "@/components/game/HeroDetailDialog";
import { GAME_FOCUS, Logo } from "@/components/hub/HubChrome";
import { CYAN, Eyebrow, GameButton, GameHeading, GameSection, GOLD, Panel } from "@/components/hub/game";
import { GAME_MAPS, GAME_MODES, ROLE_ICON } from "@/components/hub/gameData";
import { platformOf, usePlatform } from "@/components/hub/platforms";
import { fmtDate, fmtDuration, fmtNum, heroOf, mapName, modeName } from "@/components/hub/format";

export const Route = createFileRoute("/_site/")({
  staticData: { tone: "game" },
  head: () => ({
    meta: [
      { title: "Prism Strike · 3v3 Hero Arena" },
      {
        name: "description",
        content: "A free 3v3 hero shooter for PC. Six heroes, four modes, bots fill empty slots. Download for Windows, Mac or Linux.",
      },
    ],
  }),
  loader: () => getHubHome(),
  component: HomePage,
});

function HomePage() {
  const { recent, top, totals } = Route.useLoaderData();
  const [detail, setDetail] = useState(null);

  return (
    <>
      <TitleScreen totals={totals} onHero={setDetail} />
      <HeroLineup onHero={setDetail} />
      <ModesAndMaps />
      <LiveBoard top={top} recent={recent} />
      <GetIn />
      <HeroDetailDialog hero={detail} open={Boolean(detail)} onOpenChange={(open) => !open && setDetail(null)} onSelect={() => {}} />
    </>
  );
}

// ------------------------------------------------------------------ title screen
function TitleScreen({ totals, onHero }) {
  const os = usePlatform();
  const { user, isLoadingAuth, navigateToLogin } = useAuth();
  const pc = os && os !== "mobile" ? platformOf(os) : null;

  const menu = [
    { to: "/guide", label: "How to play", note: "Install, controls, playing with friends" },
    { to: "/leaderboards", label: "Leaderboards", note: "Top operatives this season" },
    { to: "/heroes", label: "Hero stats", note: "Win rates and picks for all six" },
  ];

  return (
    <section className="relative isolate flex min-h-[calc(100svh-64px)] flex-col overflow-hidden">
      <img
        src="/media/title-halo-crescent.jpg"
        alt=""
        className="absolute inset-0 -z-20 h-full w-full object-cover object-[60%_center]"
        fetchPriority="high"
      />
      <div
        className="absolute inset-0 -z-10"
        style={{
          background:
            "linear-gradient(90deg, rgba(11,7,24,.96) 0%, rgba(11,7,24,.82) 32%, rgba(11,7,24,.25) 62%, rgba(11,7,24,.1) 100%), linear-gradient(0deg, #0b0718 0%, rgba(11,7,24,0) 32%), radial-gradient(60% 50% at 75% 35%, rgba(124,58,237,.25), transparent 70%)",
        }}
      />

      <div className="mx-auto grid w-full max-w-[1320px] flex-1 items-center gap-10 px-5 py-10 sm:px-10 lg:grid-cols-[minmax(0,1fr)_400px] lg:py-10">
        <div>
          <div className="title-rise">
            <Eyebrow>Season one · PC alpha</Eyebrow>
            <h1 className="mt-4">
              <Logo size="lg" />
            </h1>
            <p className="mt-5 flex items-center gap-3 font-game text-[18px] font-semibold uppercase tracking-[0.3em] text-[#67e8f9] sm:text-[22px]">
              3 v 3 hero arena
            </p>
            <p className="mt-4 max-w-[480px] text-[18px] leading-[1.55] text-white/75">
              Pick one of six heroes, squad up with friends and fight over a city at twilight. Bots fill any empty slot,
              so a match is always one click away.
            </p>
          </div>

          <div className="title-rise mt-7 max-w-[460px]" style={{ animationDelay: "120ms" }}>
            <Link
              to="/download"
              className={`game-skew group flex items-center justify-between gap-6 bg-[#7c3aed] px-8 py-5 text-white shadow-[0_0_50px_rgba(124,58,237,.5)] transition-colors hover:bg-[#8b5cf6] ${GAME_FOCUS}`}
            >
              <span>
                <span className="block font-game text-[30px] font-extrabold uppercase leading-none tracking-[0.06em]">Play free</span>
                <span className="mt-2 block font-game text-[13px] font-semibold uppercase tracking-[0.14em] text-white/80">
                  {pc ? `Download for ${pc.name}` : os === "mobile" ? "PC game · Windows, Mac, Linux" : "Download for PC"}
                </span>
              </span>
              <span aria-hidden className="font-game text-[34px] transition-transform group-hover:translate-x-1">›</span>
            </Link>

            <nav aria-label="Hub" className="mt-4 border-l-2 border-white/15">
              {menu.map((m) => (
                <MenuRow key={m.to} to={m.to} label={m.label} note={m.note} />
              ))}
              {!isLoadingAuth &&
                (user ? (
                  <MenuRow to="/profile" label="My career" note="Your stats, matches and linked PCs" />
                ) : (
                  <button type="button" onClick={() => navigateToLogin()} className={`${MENU_ROW} w-full text-left`}>
                    <MenuText label="Sign in" note="Keep your career and climb the boards" />
                  </button>
                ))}
            </nav>
          </div>
        </div>

        <FeaturedHero onHero={onHero} />
      </div>

      <div className="border-t border-white/10 bg-[#0b0718]/70 backdrop-blur">
        <dl className="mx-auto grid max-w-[1320px] grid-cols-2 gap-y-3 px-5 py-4 font-game uppercase sm:grid-cols-5 sm:px-10">
          {[
            ["Heroes", 6],
            ["Modes", GAME_MODES.length],
            ["Maps", GAME_MAPS.length],
            ["Matches played", fmtNum(totals.matches)],
            ["Ranked players", fmtNum(totals.players)],
          ].map(([label, value]) => (
            <div key={label} className="flex items-baseline gap-3">
              <dd className="text-[24px] font-bold text-white">{value}</dd>
              <dt className="text-[12px] font-semibold tracking-[0.14em] text-white/50">{label}</dt>
            </div>
          ))}
        </dl>
      </div>
    </section>
  );
}

const MENU_ROW = `group relative -ml-[2px] block border-l-2 border-transparent py-2 pl-6 pr-4 transition-colors hover:border-[#67e8f9] hover:bg-gradient-to-r hover:from-[#67e8f9]/15 hover:to-transparent ${GAME_FOCUS}`;

function MenuRow({ to, label, note }) {
  return (
    <Link to={to} className={MENU_ROW} activeOptions={{ exact: true }}>
      <MenuText label={label} note={note} />
    </Link>
  );
}

function MenuText({ label, note }) {
  return (
    <>
      <span className="block font-game text-[20px] font-bold uppercase tracking-[0.08em] text-white group-hover:text-[#67e8f9]">{label}</span>
      <span className="block text-[14px] text-white/50">{note}</span>
    </>
  );
}

function FeaturedHero({ onHero }) {
  const [index, setIndex] = useState(0);
  const [paused, setPaused] = useState(false);
  useEffect(() => {
    if (paused || window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) return undefined;
    const t = setInterval(() => setIndex((i) => (i + 1) % HEROES.length), 5000);
    return () => clearInterval(t);
  }, [paused]);
  const hero = HEROES[index];
  const role = CLASS_INFO[hero.className];

  return (
    <div className="title-rise hidden lg:block" style={{ animationDelay: "220ms" }} onMouseEnter={() => setPaused(true)} onMouseLeave={() => setPaused(false)}>
      <Panel className="overflow-hidden">
        <button type="button" onClick={() => onHero(hero)} className={`relative block w-full text-left ${GAME_FOCUS}`} aria-label={`About ${hero.callsign}`}>
          <div className="relative h-[330px] overflow-hidden" style={{ background: `radial-gradient(70% 60% at 50% 40%, ${hero.color}55, transparent 70%)` }}>
            <img key={hero.id} src={hero.portrait} alt={`${hero.callsign}, ${hero.name}`} className="title-rise h-full w-full object-cover object-top" />
            <div className="absolute inset-x-0 bottom-0 h-32 bg-gradient-to-t from-[#100b24] to-transparent" />
          </div>
          <div className="px-6 pb-5">
            <span className="font-game text-[13px] font-semibold uppercase tracking-[0.14em]" style={{ color: role.color }}>
              {ROLE_ICON[hero.className]} {role.name}
            </span>
            <span className="mt-1 block font-game text-[42px] font-extrabold uppercase leading-none" style={{ color: GOLD }}>
              {hero.callsign}
            </span>
            <span className="mt-2 block text-[15px] italic text-white/70">“{hero.quote}”</span>
          </div>
        </button>
        <div className="grid grid-cols-6 gap-[2px] border-t border-white/10 bg-white/10">
          {HEROES.map((h, i) => (
            <button
              key={h.id}
              type="button"
              onClick={() => setIndex(i)}
              aria-label={h.callsign}
              aria-pressed={i === index}
              className={`relative h-16 overflow-hidden bg-[#100b24] ${GAME_FOCUS}`}
            >
              <img src={h.portrait} alt="" className={`h-full w-full object-cover object-top transition-opacity ${i === index ? "opacity-100" : "opacity-45 hover:opacity-80"}`} />
              {i === index && <span className="absolute inset-x-0 bottom-0 h-[3px]" style={{ background: h.color }} />}
            </button>
          ))}
        </div>
      </Panel>
    </div>
  );
}

// ------------------------------------------------------------------ heroes
function HeroLineup({ onHero }) {
  return (
    <GameSection id="heroes">
      <GameHeading eyebrow="The roster" title="Choose your hero">
        Two fighters, two mages, two healers. Each team fields one of each role, so every match is a fair fight. Pick a
        hero to read their kit.
      </GameHeading>
      <div className="mt-10 grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-6">
        {HEROES.map((h) => {
          const role = CLASS_INFO[h.className];
          return (
            <button
              key={h.id}
              type="button"
              onClick={() => onHero(h)}
              className={`group relative overflow-hidden border border-white/10 bg-[#100b24] text-left transition-[border-color,transform] duration-200 hover:-translate-y-1 hover:border-white/40 ${GAME_FOCUS}`}
            >
              <div className="relative aspect-[3/4] overflow-hidden" style={{ background: `radial-gradient(80% 70% at 50% 30%, ${h.color}50, transparent 70%)` }}>
                <img src={h.portrait} alt={`${h.callsign}, ${h.name}`} loading="lazy" className="h-full w-full object-cover object-top transition-transform duration-300 group-hover:scale-[1.04]" />
                <div className="absolute inset-x-0 bottom-0 h-2/3 bg-gradient-to-t from-[#0b0718] via-[#0b0718]/85 to-transparent" />
              </div>
              <div className="absolute inset-x-0 bottom-0 px-4 pb-4">
                <span className="font-game text-[12px] font-semibold uppercase tracking-[0.14em]" style={{ color: role.color }}>
                  {ROLE_ICON[h.className]} {role.name}
                </span>
                <span className="block font-game text-[24px] font-extrabold uppercase leading-none text-white">{h.callsign}</span>
                <span className="mt-1 block truncate text-[13px] text-white/55">{h.weapon.name}</span>
              </div>
              <span className="absolute inset-x-0 top-0 h-[3px]" style={{ background: h.color }} />
            </button>
          );
        })}
      </div>
    </GameSection>
  );
}

// ------------------------------------------------------------------ modes and maps
function ModesAndMaps() {
  return (
    <div className="border-y border-white/10 bg-[radial-gradient(60%_80%_at_80%_0%,rgba(124,58,237,.18),transparent_70%)]">
      <GameSection>
        <GameHeading eyebrow="Arenas" title="Four modes, three maps">
          Pick any mode on any map when you set up a match.
        </GameHeading>
        <div className="mt-10 grid gap-4 md:grid-cols-3">
          {GAME_MAPS.map((m) => (
            <figure key={m.id} className="group relative overflow-hidden border border-white/10 bg-[#100b24]">
              <img src={m.image} alt={`${m.name} map`} loading="lazy" className="aspect-[16/9] w-full object-cover transition-transform duration-500 group-hover:scale-[1.03]" />
              <figcaption className="px-5 pb-5 pt-4">
                <span className="font-game text-[12px] font-semibold uppercase tracking-[0.16em]" style={{ color: m.color }}>
                  {m.tag}
                </span>
                <b className="block font-game text-[24px] font-bold uppercase">{m.name}</b>
                <p className="mt-1 text-[15px] leading-[1.5] text-white/60">{m.text}</p>
              </figcaption>
            </figure>
          ))}
        </div>
        <div className="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {GAME_MODES.map((m) => (
            <Panel key={m.id} className="px-5 py-5">
              <span className="font-game text-[12px] font-semibold uppercase tracking-[0.16em] text-[#67e8f9]">{m.tag}</span>
              <b className="mt-1 block font-game text-[22px] font-bold uppercase">{m.name}</b>
              <p className="mt-2 text-[15px] leading-[1.5] text-white/60">{m.text}</p>
            </Panel>
          ))}
        </div>
      </GameSection>
    </div>
  );
}

// ------------------------------------------------------------------ live boards
function LiveBoard({ top, recent }) {
  return (
    <GameSection>
      <div className="grid gap-6 lg:grid-cols-[1fr_1.5fr]">
        <Panel className="p-6">
          <BoardHead title="Top operatives" to="/leaderboards" />
          {top.length === 0 ? (
            <BoardEmpty>No ranked players yet. Link the game and finish a match to open the board.</BoardEmpty>
          ) : (
            <ol className="mt-3">
              {top.map((p, i) => (
                <li key={p.id} className="grid grid-cols-[40px_1fr_auto] items-center gap-3 border-b border-white/10 py-3 last:border-0">
                  <span className="font-game text-[24px] font-bold" style={{ color: i === 0 ? GOLD : "#a78bfa" }}>
                    {i + 1}
                  </span>
                  <Link to="/players/$id" params={{ id: p.id }} className={`truncate font-game text-[19px] font-semibold hover:text-[#67e8f9] ${GAME_FOCUS}`}>
                    {p.display_name}
                  </Link>
                  <span className="font-game text-[14px] tabular-nums text-white/55">
                    LV {p.level} · {fmtNum(p.wins)}W
                  </span>
                </li>
              ))}
            </ol>
          )}
        </Panel>
        <Panel className="p-6">
          <BoardHead title="Latest matches" />
          {recent.length === 0 ? (
            <BoardEmpty>Matches show up here as soon as a linked player finishes one.</BoardEmpty>
          ) : (
            <ul className="mt-3">
              {recent.map((m) => (
                <li key={m.match_id} className="border-b border-white/10 last:border-0">
                  <Link
                    to="/matches/$matchId"
                    params={{ matchId: m.match_id }}
                    className={`grid grid-cols-[1fr_auto] items-center gap-3 py-3 transition-colors hover:bg-white/[.04] ${GAME_FOCUS}`}
                  >
                    <span className="min-w-0">
                      <span className="block truncate font-game text-[18px] font-semibold uppercase">
                        {modeName(m.mode)} · {mapName(m.map)}
                      </span>
                      <span className="block truncate text-[14px] text-white/50">
                        {m.players.filter((p) => !p.bot).map((p) => p.name).join(", ") || "Bots only"} · {fmtDate(m.ended_at)} ·{" "}
                        {fmtDuration(m.duration_s)}
                      </span>
                    </span>
                    <span className="flex items-center gap-4">
                      <span className="hidden gap-1 sm:flex">
                        {m.players.slice(0, 6).map((p, i) => {
                          const hero = heroOf(p.hero);
                          return <span key={i} title={hero.callsign} className="h-2.5 w-2.5 rotate-45" style={{ background: hero.color }} />;
                        })}
                      </span>
                      <span className="font-game text-[22px] font-bold tabular-nums">
                        <span className="text-[#60a5fa]">{m.score_blue}</span>
                        <span className="text-white/35"> : </span>
                        <span className="text-[#ff5c8a]">{m.score_red}</span>
                      </span>
                    </span>
                  </Link>
                </li>
              ))}
            </ul>
          )}
        </Panel>
      </div>
    </GameSection>
  );
}

function BoardHead({ title, to }) {
  return (
    <div className="flex items-center justify-between border-b border-white/15 pb-3">
      <h2 className="font-game text-[22px] font-bold uppercase tracking-[0.06em]">{title}</h2>
      {to && (
        <Link to={to} className={`font-game text-[13px] font-semibold uppercase tracking-[0.14em] text-[#67e8f9] hover:text-white ${GAME_FOCUS}`}>
          See all ›
        </Link>
      )}
    </div>
  );
}

function BoardEmpty({ children }) {
  return <p className="py-8 text-center text-[16px] text-white/50">{children}</p>;
}

// ------------------------------------------------------------------ get in
function GetIn() {
  const steps = [
    ["Download", "Pick your PC's build. It is a zip file, not an installer: unzip it and run the game.", "/download", "Get the game"],
    ["Link", "Press Link account on the title screen and approve it here, so your matches count.", "/guide", "Linking help"],
    ["Play", "Play bots solo, or host a match and send friends the invite code. No port forwarding.", "/guide", "How to play"],
  ];
  return (
    <div className="relative isolate overflow-hidden border-t border-white/10">
      <img src="/media/shot-escort.jpg" alt="" loading="lazy" className="absolute inset-0 -z-20 h-full w-full object-cover opacity-35" />
      <div className="absolute inset-0 -z-10 bg-gradient-to-b from-[#0b0718] via-[#0b0718]/70 to-[#0b0718]" />
      <GameSection>
        <GameHeading eyebrow="Three steps" title="Get in the game" />
        <div className="mt-10 grid gap-4 md:grid-cols-3">
          {steps.map(([title, text, to, cta], i) => (
            <Panel key={title} className="flex flex-col p-6">
              <span className="font-game text-[48px] font-extrabold leading-none" style={{ color: CYAN }}>
                0{i + 1}
              </span>
              <b className="mt-3 font-game text-[24px] font-bold uppercase">{title}</b>
              <p className="mt-2 flex-1 text-[16px] leading-[1.55] text-white/65">{text}</p>
              <Link to={to} className={`mt-5 font-game text-[14px] font-semibold uppercase tracking-[0.14em] text-[#67e8f9] hover:text-white ${GAME_FOCUS}`}>
                {cta} ›
              </Link>
            </Panel>
          ))}
        </div>
        <div className="mt-10 flex flex-wrap gap-4">
          <GameButton to="/download" primary>
            Download free
          </GameButton>
          <GameButton to="/guide">Read the guide</GameButton>
        </div>
      </GameSection>
    </div>
  );
}
