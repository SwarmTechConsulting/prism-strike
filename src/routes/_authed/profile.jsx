import { createFileRoute, Link } from "@tanstack/react-router";
import { useCareer } from "@/hooks/useCareer";
import { CLASS_INFO, getHero, HEROES } from "@/lib/game/heroes";
import { xpIntoLevel } from "@/lib/game/saveMatch";
import { Button } from "@/components/ui/button";
import { ArrowLeft, Crown } from "lucide-react";

export const Route = createFileRoute("/_authed/profile")({
  ssr: false,
  head: () => ({ meta: [{ title: "Career · Prism Strike" }] }),
  component: ProfilePage,
});

const fmtDate = (value) =>
  value
    ? new Date(value).toLocaleDateString("en-GB", { day: "2-digit", month: "short", year: "numeric" })
    : "—";

const fmtDuration = (seconds) => {
  const s = Math.max(0, Math.round(seconds || 0));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
};

function ProfilePage() {
  const { profile, matches, favorite, loading } = useCareer();

  const wins = profile?.wins || 0;
  const losses = profile?.losses || 0;
  const played = profile?.matches_played || 0;
  const winRate = played ? Math.round((wins / played) * 100) : 0;
  const kd = profile?.deaths ? (profile.kills / profile.deaths).toFixed(2) : String(profile?.kills || 0);
  const favHero = favorite ? getHero(favorite) : null;
  const into = xpIntoLevel(profile?.xp || 0);

  const heroCounts = HEROES.map((h) => ({
    hero: h,
    count: matches.filter((m) => m.hero_id === h.id).length,
  }))
    .filter((h) => h.count > 0)
    .sort((a, b) => b.count - a.count);
  const maxCount = heroCounts[0]?.count || 1;

  return (
    <div className="relative min-h-screen bg-background">
      <div className="pointer-events-none absolute inset-x-0 top-0 -z-10 h-80 prism-wash opacity-80" />
      <header className="border-b border-border/60 glass-panel">
        <div className="mx-auto flex max-w-5xl items-center justify-between px-5 py-3.5">
          <Link to="/" className="inline-flex items-center gap-2 text-sm font-semibold text-muted-foreground hover:text-foreground">
            <ArrowLeft className="h-4 w-4" /> Lobby
          </Link>
          <p className="font-display text-[13px] font-extrabold tracking-[0.18em]">CAREER</p>
          <Button asChild size="sm" className="rounded-xl">
            <Link to="/">Play</Link>
          </Button>
        </div>
      </header>

      <main className="mx-auto max-w-5xl px-5 py-8">
        {loading ? (
          <div className="h-40 animate-pulse rounded-[26px] bg-secondary/60" />
        ) : (
          <>
            <div className="flex flex-wrap items-end justify-between gap-4">
              <div>
                <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-muted-foreground">
                  Operative
                </p>
                <h1 className="font-display text-4xl font-extrabold tracking-tight">
                  {profile?.display_name || "New operative"}
                </h1>
                <p className="mt-1 text-sm text-muted-foreground">
                  Level {profile?.level || 1} · {played} matches · {winRate}% win rate
                </p>
              </div>
              {favHero && (
                <div
                  className="rounded-2xl px-4 py-3 text-white"
                  style={{ background: `linear-gradient(140deg, ${favHero.color}, ${favHero.glow})` }}
                >
                  <p className="text-[10px] uppercase tracking-[0.16em] text-white/80">Most played</p>
                  <p className="font-display text-lg font-extrabold leading-tight">{favHero.callsign}</p>
                </div>
              )}
            </div>

            <div className="mt-5 grid gap-3 sm:grid-cols-4">
              {[
                { label: "Record", value: `${wins}W · ${losses}L` },
                { label: "K / D", value: kd },
                { label: "Kills", value: profile?.kills || 0 },
                { label: "Damage", value: (profile?.damage_dealt || 0).toLocaleString("en-US") },
              ].map((tile) => (
                <div key={tile.label} className="rounded-2xl border border-border/70 bg-card p-4">
                  <p className="text-[10px] font-semibold uppercase tracking-[0.16em] text-muted-foreground">
                    {tile.label}
                  </p>
                  <p className="font-display text-2xl font-extrabold leading-tight">{tile.value}</p>
                </div>
              ))}
            </div>

            <div className="mt-3 rounded-2xl border border-border/70 bg-card p-4">
              <div className="flex items-center justify-between text-[11px] font-semibold uppercase tracking-[0.14em] text-muted-foreground">
                <span>Level {profile?.level || 1}</span>
                <span>{into} / 600 XP</span>
              </div>
              <div className="mt-2 h-2 overflow-hidden rounded-full bg-secondary">
                <div className="h-full rounded-full prism-gradient" style={{ width: `${(into / 600) * 100}%` }} />
              </div>
            </div>

            {heroCounts.length > 0 && (
              <section className="mt-8">
                <h2 className="font-display text-lg font-extrabold tracking-tight">Hero breakdown</h2>
                <div className="mt-3 space-y-2">
                  {heroCounts.map(({ hero, count }) => (
                    <div key={hero.id} className="flex items-center gap-3">
                      <span className="w-24 shrink-0 font-display text-[12px] font-bold">{hero.callsign}</span>
                      <span className="w-20 shrink-0 text-[11px] text-muted-foreground">
                        {CLASS_INFO[hero.className].name}
                      </span>
                      <div className="h-2 flex-1 overflow-hidden rounded-full bg-secondary">
                        <div
                          className="h-full rounded-full"
                          style={{ width: `${(count / maxCount) * 100}%`, background: hero.color }}
                        />
                      </div>
                      <span className="w-10 text-right text-[11px] tabular-nums text-muted-foreground">
                        {count}
                      </span>
                    </div>
                  ))}
                </div>
              </section>
            )}

            <section className="mt-8">
              <h2 className="font-display text-lg font-extrabold tracking-tight">Match history</h2>
              {matches.length === 0 ? (
                <div className="mt-3 rounded-2xl border border-dashed border-border bg-card/60 p-8 text-center">
                  <p className="font-display text-sm font-bold">No matches recorded yet</p>
                  <p className="mt-1 text-[13px] text-muted-foreground">
                    Deploy into the arena and your results land here.
                  </p>
                </div>
              ) : (
                <div className="mt-3 overflow-hidden rounded-2xl border border-border/70">
                  <div className="grid grid-cols-[1fr_auto_auto_auto] gap-3 bg-secondary/60 px-4 py-2 text-[10px] font-semibold uppercase tracking-[0.14em] text-muted-foreground">
                    <span>Match</span>
                    <span className="w-16 text-right">K / D</span>
                    <span className="w-20 text-right">Damage</span>
                    <span className="w-16 text-right">Date</span>
                  </div>
                  {matches.map((m, i) => {
                    const hero = getHero(m.hero_id);
                    return (
                      <div
                        key={m.id || i}
                        className={`grid grid-cols-[1fr_auto_auto_auto] items-center gap-3 px-4 py-2.5 text-[12.5px] ${
                          i % 2 ? "bg-secondary/20" : ""
                        }`}
                      >
                        <div className="flex min-w-0 items-center gap-2">
                          <span
                            className="h-2 w-2 shrink-0 rounded-full"
                            style={{ background: hero.color }}
                          />
                          <span className="truncate font-display text-[12px] font-bold">{hero.callsign}</span>
                          <span className="truncate text-muted-foreground">{m.mode_name || m.mode}</span>
                          <span
                            className="ml-auto shrink-0 rounded-full px-2 py-0.5 text-[10px] font-bold uppercase"
                            style={{
                              background:
                                m.result === "win" ? "#dcfce7" : m.result === "loss" ? "#fee2e2" : "#e2e8f0",
                              color:
                                m.result === "win" ? "#15803d" : m.result === "loss" ? "#b91c1c" : "#475569",
                            }}
                          >
                            {m.result}
                          </span>
                          {m.mvp?.startsWith("You") && <Crown className="h-3.5 w-3.5 text-amber-500" />}
                        </div>
                        <span className="w-16 text-right tabular-nums">
                          {m.kills} / {m.deaths}
                        </span>
                        <span className="w-20 text-right tabular-nums text-muted-foreground">
                          {(m.damage || 0).toLocaleString("en-US")}
                        </span>
                        <span className="w-16 text-right text-[11px] text-muted-foreground">
                          {fmtDate(m.created_date)}
                        </span>
                        <span className="hidden">{fmtDuration(m.duration_seconds)}</span>
                      </div>
                    );
                  })}
                </div>
              )}
            </section>
          </>
        )}
      </main>
    </div>
  );
}