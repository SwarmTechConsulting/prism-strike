import { useMemo, useState } from "react";
import { createFileRoute, useNavigate, Link } from "@tanstack/react-router";
import { CLASS_INFO, CLASS_ORDER, HEROES, heroesByClass } from "@/lib/game/heroes";
import { MODES } from "@/lib/game/modes";
import HeroCard from "@/components/game/HeroCard";
import ModeCard from "@/components/game/ModeCard";
import HeroDetailDialog from "@/components/game/HeroDetailDialog";
import CareerStrip from "@/components/game/CareerStrip";
import { useCareer } from "@/hooks/useCareer";
import { useAuth } from "@/lib/AuthContext";
import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";
import { Keyboard, MousePointer2, Play, Sparkles, UserRound } from "lucide-react";

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "Prism Strike · 3v3 Hero Arena" },
      {
        name: "description",
        content:
          "A bright, fast 3v3 hero shooter. Pick a Fighter, Mage or Healer, fill the arena with bots, and charge your ultimate.",
      },
    ],
  }),
  component: LobbyPage,
});

function LobbyPage() {
  const navigate = useNavigate();
  const { user, navigateToLogin } = useAuth();
  const { profile, matches, favorite, loading } = useCareer();
  const [modeId, setModeId] = useState("tdm");
  const [heroId, setHeroId] = useState("bulwark");
  const [classFilter, setClassFilter] = useState("all");
  const [detail, setDetail] = useState(null);

  const hero = useMemo(() => HEROES.find((h) => h.id === heroId) || HEROES[0], [heroId]);
  const mode = useMemo(() => MODES.find((m) => m.id === modeId) || MODES[0], [modeId]);
  const roster = classFilter === "all" ? HEROES : heroesByClass(classFilter);

  const deploy = () => navigate({ to: "/match", search: { mode: modeId, hero: heroId } });

  return (
    <div className="relative min-h-screen overflow-x-hidden bg-background">
      <div className="pointer-events-none absolute inset-x-0 top-0 -z-10 h-[720px] prism-wash opacity-90" />

      <header className="sticky top-0 z-30 border-b border-border/60 glass-panel">
        <div className="mx-auto flex max-w-7xl items-center justify-between px-5 py-3.5">
          <div className="flex items-center gap-3">
            <div className="relative flex h-9 w-9 items-center justify-center overflow-hidden rounded-xl prism-gradient">
              <Sparkles className="h-4 w-4 text-white" />
            </div>
            <div className="leading-none">
              <p className="font-display text-[15px] font-extrabold tracking-[0.14em]">PRISM STRIKE</p>
              <p className="mt-1 text-[10px] uppercase tracking-[0.2em] text-muted-foreground">
                3v3 hero arena
              </p>
            </div>
          </div>
          <div className="flex items-center gap-2">
            {user ? (
              <Link
                to="/profile"
                className="hidden items-center gap-1.5 rounded-full border border-border/70 bg-card/70 px-3 py-1.5 text-[11px] font-semibold text-foreground sm:inline-flex"
              >
                <UserRound className="h-3.5 w-3.5" /> Career · Lv {profile?.level || 1}
              </Link>
            ) : (
              <button
                type="button"
                onClick={() => navigateToLogin()}
                className="hidden text-[12px] font-semibold text-muted-foreground hover:text-foreground sm:block"
              >
                Sign in
              </button>
            )}
            <Button onClick={deploy} className="rounded-xl font-semibold">
              <Play className="mr-1.5 h-4 w-4" /> Deploy
            </Button>
          </div>
        </div>
      </header>

      <main className="mx-auto max-w-7xl px-5 pb-20">
        <section className="grid items-center gap-10 py-12 lg:grid-cols-[1.05fr_0.95fr] lg:py-16">
          <div>
            <span className="inline-flex items-center gap-2 rounded-full border border-border/70 bg-card/80 px-3 py-1.5 text-[11px] font-semibold uppercase tracking-[0.18em] text-muted-foreground">
              <span className="h-1.5 w-1.5 rounded-full bg-primary" /> Season one · Sunshine protocol
            </span>
            <h1 className="mt-5 font-display text-[2.6rem] font-extrabold leading-[1.02] tracking-tight sm:text-6xl">
              Sunshine, rainbows,
              <br />
              and <span className="prism-text">very loud</span> teamwork.
            </h1>
            <p className="mt-5 max-w-xl text-[15px] leading-relaxed text-muted-foreground">
              A three versus three hero shooter set in bright, wide-open arenas. Pick a Fighter, a
              Mage or a Healer, let bots fill the other five slots, and charge an ultimate that
              rewrites the fight.
            </p>

            <div className="mt-7 flex flex-wrap items-center gap-3">
              <Button size="lg" onClick={deploy} className="rounded-xl px-6 text-[15px] font-semibold">
                <Play className="mr-2 h-4 w-4" /> Deploy as {hero.callsign}
              </Button>
              <span className="text-xs text-muted-foreground">
                {mode.name} · {hero.weapon.name}
              </span>
            </div>

            <div className="mt-8 flex flex-wrap gap-2">
              {[
                { icon: MousePointer2, label: "Mouse aim · pointer lock" },
                { icon: Keyboard, label: "WASD · Space · Shift" },
                { icon: Sparkles, label: "Q for ultimate" },
              ].map((item) => (
                <span
                  key={item.label}
                  className="inline-flex items-center gap-2 rounded-full border border-border/70 bg-card/70 px-3 py-1.5 text-[11.5px] font-medium text-muted-foreground"
                >
                  <item.icon className="h-3.5 w-3.5" /> {item.label}
                </span>
              ))}
            </div>
          </div>

          <div className="relative">
            <div
              className="relative overflow-hidden rounded-[34px] p-7 soft-shadow"
              style={{ background: `linear-gradient(150deg, ${hero.color}, ${hero.glow})` }}
            >
              <div className="absolute -right-10 -top-14 h-48 w-48 rounded-full bg-white/25 blur-2xl" />
              <div className="absolute -bottom-16 -left-10 h-52 w-52 rounded-full bg-white/20 blur-2xl" />
              <p className="relative text-[11px] font-semibold uppercase tracking-[0.24em] text-white/80">
                Now deploying
              </p>
              <p className="relative mt-1 font-display text-4xl font-extrabold tracking-tight text-white">
                {hero.callsign}
              </p>
              <p className="relative text-sm text-white/85">
                {CLASS_INFO[hero.className].name} · {hero.timeline}
              </p>

              <div className="relative mt-6 grid grid-cols-3 gap-2">
                {[
                  { k: "Health", v: hero.hp },
                  { k: "Weapon", v: `${hero.weapon.ammo} rnd` },
                  { k: "Ult", v: hero.ultimate.name.split(" ")[0] },
                ].map((s) => (
                  <div key={s.k} className="rounded-2xl bg-white/15 p-3 backdrop-blur-sm">
                    <p className="text-[10px] uppercase tracking-[0.14em] text-white/70">{s.k}</p>
                    <p className="mt-1 font-display text-sm font-bold text-white">{s.v}</p>
                  </div>
                ))}
              </div>

              <p className="relative mt-5 text-[13px] leading-relaxed text-white/90">
                {hero.ultimate.detail}
              </p>
            </div>

            <div className="absolute -bottom-6 -left-4 hidden rotate-[-4deg] rounded-2xl border border-border/70 bg-card px-4 py-3 shadow-lg sm:block float-slow">
              <p className="text-[10px] uppercase tracking-[0.16em] text-muted-foreground">Mode</p>
              <p className="font-display text-sm font-bold">{mode.name}</p>
            </div>
            <div className="absolute -right-3 top-6 hidden rotate-[5deg] rounded-2xl border border-border/70 bg-card px-4 py-3 shadow-lg sm:block float-slower">
              <p className="text-[10px] uppercase tracking-[0.16em] text-muted-foreground">Team</p>
              <p className="font-display text-sm font-bold">3 vs 3 · bots fill</p>
            </div>
          </div>
        </section>

        {user ? (
          <section className="pt-2">
            <CareerStrip profile={profile} matches={matches} favorite={favorite} loading={loading} />
          </section>
        ) : (
          <section className="flex flex-wrap items-center justify-between gap-3 rounded-[26px] border border-border/70 bg-card/70 px-5 py-4">
            <div>
              <p className="font-display text-sm font-bold">Keep a career record</p>
              <p className="text-[12px] text-muted-foreground">
                Sign in and every match saves your level, record and hero history.
              </p>
            </div>
            <Button variant="outline" className="rounded-xl" onClick={() => navigateToLogin()}>
              Sign in
            </Button>
          </section>
        )}

        <section id="modes" className="pt-6">
          <div className="flex items-end justify-between gap-4">
            <div>
              <h2 className="font-display text-2xl font-extrabold tracking-tight">Choose a mode</h2>
              <p className="mt-1 text-sm text-muted-foreground">
                Short, bright and loud. Every match feeds your career record.
              </p>
            </div>
          </div>
          <div className="mt-5 grid gap-4 md:grid-cols-3">
            {MODES.map((m) => (
              <ModeCard key={m.id} mode={m} selected={m.id === modeId} onSelect={setModeId} />
            ))}
          </div>
        </section>

        <section id="roster" className="pt-14">
          <div className="flex flex-wrap items-end justify-between gap-4">
            <div>
              <h2 className="font-display text-2xl font-extrabold tracking-tight">The roster</h2>
              <p className="mt-1 text-sm text-muted-foreground">
                Six heroes, two per class, pulled from six different centuries.
              </p>
            </div>
            <div className="flex flex-wrap gap-1.5 rounded-full border border-border/70 bg-card/70 p-1">
              {[{ id: "all", name: "All" }, ...CLASS_ORDER.map((c) => CLASS_INFO[c])].map((c) => (
                <button
                  key={c.id}
                  type="button"
                  onClick={() => setClassFilter(c.id)}
                  className={cn(
                    "rounded-full px-3.5 py-1.5 text-[12px] font-semibold transition-colors",
                    classFilter === c.id
                      ? "bg-foreground text-background"
                      : "text-muted-foreground hover:text-foreground",
                  )}
                >
                  {c.name}
                </button>
              ))}
            </div>
          </div>

          <div className="mt-5 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {roster.map((h) => (
              <HeroCard
                key={h.id}
                hero={h}
                selected={h.id === heroId}
                onSelect={setHeroId}
                onDetails={setDetail}
              />
            ))}
          </div>
        </section>

        <section className="mt-14 grid gap-4 rounded-[26px] border border-border/70 bg-card/60 p-6 sm:grid-cols-3">
          {CLASS_ORDER.map((id) => {
            const cls = CLASS_INFO[id];
            return (
              <div key={id}>
                <div className="flex items-center gap-2">
                  <span className="h-2.5 w-2.5 rounded-full" style={{ background: cls.color }} />
                  <p className="font-display text-sm font-bold uppercase tracking-[0.12em]">
                    {cls.name}
                  </p>
                </div>
                <p className="mt-2 text-[13px] leading-relaxed text-muted-foreground">
                  {cls.summary}
                </p>
              </div>
            );
          })}
        </section>
      </main>

      <HeroDetailDialog
        hero={detail}
        open={Boolean(detail)}
        onOpenChange={(open) => !open && setDetail(null)}
        onSelect={setHeroId}
      />
    </div>
  );
}