import { Button } from "@/components/ui/button";
import { getHero } from "@/lib/game/heroes";
import { RotateCcw, Home, Crown } from "lucide-react";

const fmtTime = (seconds) => {
  const s = Math.max(0, Math.round(seconds));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
};

function Stat({ label, value }) {
  return (
    <div className="rounded-2xl bg-secondary/60 px-3 py-2.5 text-center">
      <p className="text-[10px] font-semibold uppercase tracking-[0.14em] text-muted-foreground">
        {label}
      </p>
      <p className="font-display text-lg font-extrabold leading-tight">{value}</p>
    </div>
  );
}

function Board({ rows, title, accent }) {
  return (
    <div>
      <p className="mb-1.5 text-[10px] font-semibold uppercase tracking-[0.18em]" style={{ color: accent }}>
        {title}
      </p>
      <div className="overflow-hidden rounded-xl border border-border/70">
        {rows.map((row, i) => (
          <div
            key={`${row.name}-${i}`}
            className={`flex items-center gap-2 px-2.5 py-1.5 text-[12px] ${
              row.isPlayer ? "bg-primary/10 font-semibold" : i % 2 ? "bg-secondary/30" : ""
            }`}
          >
            <span className="w-16 shrink-0 truncate font-display text-[11px] font-bold">{row.hero}</span>
            <span className="flex-1 truncate text-muted-foreground">{row.name}</span>
            <span className="w-10 text-right tabular-nums">{row.kills}</span>
            <span className="w-10 text-right tabular-nums text-muted-foreground">{row.deaths}</span>
            <span className="w-14 text-right tabular-nums text-muted-foreground">{row.damage}</span>
          </div>
        ))}
      </div>
    </div>
  );
}

export default function MatchResults({ results, saved, onPlayAgain, onLobby }) {
  const hero = getHero(results.heroId);
  const won = results.result === "win";
  const draw = results.result === "draw";

  return (
    <div className="absolute inset-0 z-20 flex items-center justify-center overflow-y-auto bg-[#0b0616]/80 px-4 py-8 backdrop-blur-md">
      <div className="w-full max-w-2xl rounded-[28px] border border-white/10 bg-card p-6 shadow-2xl">
        <div className="text-center">
          <p className="text-[11px] font-semibold uppercase tracking-[0.24em] text-muted-foreground">
            {results.modeName}
          </p>
          <h2
            className={`mt-1 font-display text-4xl font-extrabold tracking-tight ${
              won ? "prism-text" : draw ? "text-foreground" : "text-destructive"
            }`}
          >
            {won ? "Victory" : draw ? "Draw" : "Defeat"}
          </h2>
          <p className="mt-1 font-display text-lg font-bold">
            <span style={{ color: "#3b82f6" }}>{results.scoreBlue}</span>
            <span className="mx-2 text-muted-foreground">—</span>
            <span style={{ color: "#ff5c8a" }}>{results.scoreRed}</span>
          </p>
          {results.mvp && (
            <span className="mt-2 inline-flex items-center gap-1.5 rounded-full bg-amber-100 px-3 py-1 text-[11px] font-semibold text-amber-800">
              <Crown className="h-3.5 w-3.5" /> MVP {results.mvp}
            </span>
          )}
        </div>

        <div className="mt-5 grid grid-cols-3 gap-2 sm:grid-cols-6">
          <Stat label="Hero" value={hero.callsign} />
          <Stat label="Kills" value={results.kills} />
          <Stat label="Deaths" value={results.deaths} />
          <Stat label="Damage" value={results.damage} />
          <Stat label="Best streak" value={results.bestStreak} />
          <Stat label="Time" value={fmtTime(results.durationSeconds)} />
        </div>

        <div className="mt-5 grid gap-4 sm:grid-cols-2">
          <Board
            title="Your team"
            accent="#3b82f6"
            rows={results.scoreboard.filter((r) => r.team === "blue")}
          />
          <Board
            title="Enemy team"
            accent="#ff5c8a"
            rows={results.scoreboard.filter((r) => r.team === "red")}
          />
        </div>

        <p className="mt-4 text-center text-[11px] text-muted-foreground">
          {saved === "saving" && "Saving to your career…"}
          {saved === "error" && "Career save failed, but the match is over."}
          {typeof saved === "string" && saved.startsWith("saved:") &&
            `Career updated · +${saved.split(":")[1]} XP`}
        </p>

        <div className="mt-4 flex flex-col gap-2 sm:flex-row">
          <Button onClick={onPlayAgain} className="flex-1 rounded-xl font-semibold">
            <RotateCcw className="mr-2 h-4 w-4" /> Play again
          </Button>
          <Button onClick={onLobby} variant="outline" className="flex-1 rounded-xl font-semibold">
            <Home className="mr-2 h-4 w-4" /> Back to lobby
          </Button>
        </div>
      </div>
    </div>
  );
}