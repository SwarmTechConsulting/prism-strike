import { Link, useMatches } from "@tanstack/react-router";
import { useAuth } from "@/lib/AuthContext";

const AURORA =
  "radial-gradient(40% 50% at 20% 30%, rgba(255,143,177,.45), transparent 70%), radial-gradient(45% 55% at 60% 20%, rgba(109,75,255,.35), transparent 70%), radial-gradient(35% 45% at 90% 40%, rgba(120,200,255,.35), transparent 70%)";

export const GAME_FOCUS =
  "focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-[3px] focus-visible:outline-[#67e8f9]";

const NAV = [
  { to: "/guide", label: "How to play" },
  { to: "/leaderboards", label: "Leaderboards" },
  { to: "/heroes", label: "Hero stats" },
];

const NAV_LINK = `font-game text-[13px] font-semibold uppercase tracking-[0.12em] text-white/70 transition-colors duration-200 hover:text-white ${GAME_FOCUS}`;
const NAV_ACTIVE = { className: "!text-[#67e8f9]" };

export function Logo({ size = "sm" }) {
  const big = size === "lg";
  return (
    <span className={`block font-game font-extrabold uppercase leading-none ${big ? "text-[54px] tracking-[0.04em] sm:text-[80px] lg:text-[96px]" : "text-[20px] tracking-[0.08em]"}`}>
      <span className="text-white">Prism</span>
      <span className="text-[#a78bfa]">{big ? <br /> : " "}Strike</span>
    </span>
  );
}

/**
 * Header and footer around every hub page (not the auth pages or the browser match).
 * Routes with `staticData: { tone: "game" }` (home, download, guide) get the dark game
 * look edge to edge; the stats pages keep the light dusk content area.
 */
export default function HubChrome({ children }) {
  const { user, isLoadingAuth, navigateToLogin, logout } = useAuth();
  const game = useMatches({ select: (ms) => ms.some((m) => m.staticData?.tone === "game") });

  return (
    <div className={`relative min-h-screen overflow-x-hidden ${game ? "bg-[#0b0718] font-gamebody text-white" : "bg-background text-foreground"}`}>
      <header className="sticky top-0 z-40 border-b border-white/10 bg-[#0b0718]/85 text-white backdrop-blur-md">
        <div className="mx-auto flex max-w-[1320px] flex-wrap items-center justify-between gap-x-8 gap-y-3 px-5 py-3 sm:px-10">
          <Link to="/" className={`block ${GAME_FOCUS}`} aria-label="Prism Strike home">
            <Logo />
          </Link>
          <nav className="flex flex-wrap items-center gap-x-6 gap-y-2">
            {NAV.map((item) => (
              <Link key={item.to} to={item.to} className={NAV_LINK} activeProps={NAV_ACTIVE}>
                {item.label}
              </Link>
            ))}
            {isLoadingAuth ? (
              <span className="w-16" />
            ) : user ? (
              <>
                <Link to="/profile" className={NAV_LINK} activeProps={NAV_ACTIVE}>
                  My career
                </Link>
                <button type="button" onClick={() => logout()} className={`${NAV_LINK} border-0 bg-transparent !text-white/45 hover:!text-white`}>
                  Sign out
                </button>
              </>
            ) : (
              <button type="button" onClick={() => navigateToLogin()} className={`${NAV_LINK} border-0 bg-transparent`}>
                Sign in
              </button>
            )}
            <Link
              to="/download"
              className={`game-skew bg-[#7c3aed] px-6 py-2 font-game text-[13px] font-bold uppercase tracking-[0.12em] text-white transition-colors hover:bg-[#8b5cf6] ${GAME_FOCUS}`}
            >
              Download
            </Link>
          </nav>
        </div>
      </header>

      {game ? (
        <main>{children}</main>
      ) : (
        <>
          <div className="dusk-drift pointer-events-none absolute -left-[10%] top-[40px] h-[820px] w-[120%]" style={{ background: AURORA }} />
          <div className="relative mx-auto max-w-[1240px] px-5 sm:px-10">
            <main className="pb-20">{children}</main>
          </div>
        </>
      )}

      <footer className="relative border-t border-white/10 bg-[#0b0718] text-white/55">
        <div className="mx-auto flex max-w-[1320px] flex-wrap items-center justify-between gap-4 px-5 py-6 font-game text-[12px] uppercase tracking-[0.12em] sm:px-10">
          <span>Prism Strike · 3v3 hero arena · PC alpha</span>
          <span className="flex flex-wrap gap-5">
            <Link to="/download" className={NAV_LINK}>Download</Link>
            <Link to="/guide" className={NAV_LINK}>How to play</Link>
            <Link to="/match" search={{ mode: "tdm", hero: "bulwark" }} className={NAV_LINK}>Browser practice</Link>
            <a href="https://github.com/SwarmTechConsulting/prism-strike" className={NAV_LINK}>Source</a>
          </span>
        </div>
      </footer>
    </div>
  );
}
