import { Link } from "@tanstack/react-router";
import { FOCUS } from "@/components/lobby/styles";
import { useAuth } from "@/lib/AuthContext";

const AURORA =
  "radial-gradient(40% 50% at 20% 30%, rgba(255,143,177,.45), transparent 70%), radial-gradient(45% 55% at 60% 20%, rgba(109,75,255,.35), transparent 70%), radial-gradient(35% 45% at 90% 40%, rgba(120,200,255,.35), transparent 70%)";

const NAV = [
  { to: "/download", label: "Download" },
  { to: "/leaderboards", label: "Leaderboards" },
  { to: "/heroes", label: "Hero stats" },
];

const NAV_LINK = `text-[12px] uppercase tracking-[0.14em] text-[#1A1430] transition-colors duration-200 hover:text-[#6D4BFF] ${FOCUS}`;

/** Header, aurora backdrop and footer around every hub page (not the auth pages or the browser match). */
export default function HubChrome({ children }) {
  const { user, isLoadingAuth, navigateToLogin, logout } = useAuth();
  return (
    <div className="relative min-h-screen overflow-x-hidden bg-background text-foreground">
      <div className="dusk-drift pointer-events-none absolute -left-[10%] -top-[120px] h-[820px] w-[120%]" style={{ background: AURORA }} />
      <div className="relative mx-auto max-w-[1240px] px-5 sm:px-10">
        <header className="flex flex-wrap items-center justify-between gap-x-8 gap-y-4 border-b border-[#1A1430]/25 py-[22px]">
          <Link to="/" className={`block ${FOCUS}`}>
            <span className="block font-display text-[18px] tracking-[0.14em] sm:text-[22px]">PRISM STRIKE</span>
            <span className="mt-[5px] block text-[9px] font-semibold uppercase tracking-[0.22em] text-[#6D4BFF]">Web hub</span>
          </Link>
          <nav className="flex flex-wrap items-center gap-x-6 gap-y-2">
            {NAV.map((item) => (
              <Link key={item.to} to={item.to} className={NAV_LINK} activeProps={{ className: "!text-[#6D4BFF]" }}>
                {item.label}
              </Link>
            ))}
            {isLoadingAuth ? (
              <span className="w-16" />
            ) : user ? (
              <>
                <Link to="/profile" className={NAV_LINK} activeProps={{ className: "!text-[#6D4BFF]" }}>
                  My career
                </Link>
                <button type="button" onClick={() => logout()} className={`${NAV_LINK} border-0 bg-transparent text-[#5a5278]`}>
                  Sign out
                </button>
              </>
            ) : (
              <button
                type="button"
                onClick={() => navigateToLogin()}
                className={`border border-[#1A1430] px-4 py-2 text-[11px] font-semibold uppercase tracking-[0.16em] transition-colors hover:bg-[#1A1430] hover:text-[#F4F2FF] ${FOCUS}`}
              >
                Sign in
              </button>
            )}
          </nav>
        </header>

        <main className="pb-20">{children}</main>

        <footer className="flex flex-wrap items-center justify-between gap-4 border-t border-[#1A1430] py-6 text-[11px] uppercase tracking-[0.14em] text-[#5a5278]">
          <span>Prism Strike · 3v3 hero arena</span>
          <span className="flex flex-wrap gap-5">
            <Link to="/download" className={NAV_LINK}>Get the PC game</Link>
            <Link to="/match" search={{ mode: "tdm", hero: "bulwark" }} className={NAV_LINK}>Browser practice</Link>
            <a href="https://github.com/SwarmTechConsulting/prism-strike" className={NAV_LINK}>Source</a>
          </span>
        </footer>
      </div>
    </div>
  );
}
