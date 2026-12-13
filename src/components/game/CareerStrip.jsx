import { CLASS_INFO, getHero } from "@/lib/game/heroes";
import { xpIntoLevel } from "@/lib/game/saveMatch";
import { cn } from "@/lib/utils";

function Tile({ label, value, hint, accent }) {
  return (
    <div className="rounded-2xl border border-border/70 bg-card p-4">
      <p className="text-[10px] font-semibold uppercase tracking-[0.16em] text-muted-foreground">
        {label}
      </p>
      <p className={cn("font-display text-2xl font-extrabold leading-tight")} style={accent ? { color: accent } : undefined}>
        {value}
      </p>
      {hint && <p className="mt-0.5 text-[11px] text-muted-foreground">{hint}</p>}
    </div>
  );
}

export default function CareerStrip({ profile, matches, favorite, loading }) {
  if (loading) {
    return (
      <div className="grid gap-3 sm:grid-cols-4">
        {[0, 1, 2, 3].map((i) => (
          <div key={i} className="h-[92px] animate-pulse rounded-2xl bg-secondary/70" />
        ))}
      </div>
    );
  }

  const level = profile?.level || 1;
  const xp = profile?.xp || 0;
  const into = xpIntoLevel(xp);
  const wins = profile?.wins || 0;
  const losses = profile?.losses || 0;
  const kd = profile?.deaths ? (profile.kills / profile.deaths).toFixed(2) : (profile?.kills || 0).toFixed(2);
  const fav = favorite ? getHero(favorite) : null;
  const recent = matches.slice(0, 6);

  return (
    <div className="rounded-[26px] border border-border/70 bg-card/70 p-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <p className="font-display text-sm font-bold uppercase tracking-[0.16em]">
          Career · {profile?.display_name || "New operative"}
        </p>
        <div className="flex items-center gap-1.5">
          {recent.length === 0 ? (
            <span className="text-[11px] text-muted-foreground">No matches yet</span>
          ) : (
            recent.map((m, i) => (
              <span
                key={m.id || i}
                className="h-2.5 w-2.5 rounded-full"
                style={{
                  background:
                    m.result === "win" ? "#22c55e" : m.result === "loss" ? "#ef4444" : "#94a3b8",
                }}
                title={`${m.mode_name || m.mode} · ${m.result}`}
              />
            ))
          )}
        </div>
      </div>

      <div className="mt-3 grid gap-3 sm:grid-cols-4">
        <div className="rounded-2xl border border-border/70 bg-background/60 p-4">
          <p className="text-[10px] font-semibold uppercase tracking-[0.16em] text-muted-foreground">
            Level
          </p>
          <p className="font-display text-2xl font-extrabold leading-tight prism-text">{level}</p>
          <div className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-secondary">
            <div className="h-full rounded-full prism-gradient" style={{ width: `${(into / 600) * 100}%` }} />
          </div>
          <p className="mt-1 text-[10.5px] text-muted-foreground">{into} / 600 XP</p>
        </div>
        <Tile label="Record" value={`${wins}W · ${losses}L`} hint={`${profile?.matches_played || 0} matches played`} />
        <Tile label="K / D" value={kd} hint={`${profile?.kills || 0} kills · ${profile?.deaths || 0} deaths`} />
        <div className="rounded-2xl border border-border/70 bg-background/60 p-4">
          <p className="text-[10px] font-semibold uppercase tracking-[0.16em] text-muted-foreground">
            Favourite hero
          </p>
          <p className="font-display text-xl font-extrabold leading-tight">
            {fav ? fav.callsign : "—"}
          </p>
          <p className="text-[11px] text-muted-foreground">
            {fav ? CLASS_INFO[fav.className].name : "Play a match to find out"}
          </p>
        </div>
      </div>
    </div>
  );
}