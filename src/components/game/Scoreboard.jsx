import { cn } from "@/lib/utils";

const TEAMS = [
  { id: "blue", label: "Blue team", accent: "#3b82f6" },
  { id: "red", label: "Red team", accent: "#ff5c8a" },
];

export default function Scoreboard({ hud }) {
  const roster = hud?.roster || [];

  return (
    <div className="pointer-events-none absolute inset-0 z-20 flex items-center justify-center bg-[#0b0616]/70 px-4 backdrop-blur-md">
      <div className="w-full max-w-2xl rounded-[24px] border border-white/15 bg-[#120a24]/92 p-5 text-white shadow-2xl">
        <div className="flex items-center justify-between">
          <p className="font-display text-lg font-extrabold tracking-tight">Scoreboard</p>
          <p className="text-[10px] uppercase tracking-[0.2em] text-white/50">hold tab</p>
        </div>

        <div className="mt-4 grid gap-4 sm:grid-cols-2">
          {TEAMS.map((team) => {
            const rows = roster
              .filter((r) => r.team === team.id)
              .sort((a, b) => b.kills - a.kills || a.deaths - b.deaths);
            return (
              <div key={team.id}>
                <div className="flex items-center justify-between border-b border-white/15 pb-1.5">
                  <span
                    className="text-[11px] font-bold uppercase tracking-[0.16em]"
                    style={{ color: team.accent }}
                  >
                    {team.label}
                  </span>
                  <span className="text-[10px] font-semibold uppercase tracking-[0.14em] text-white/40">
                    K / D / DMG
                  </span>
                </div>
                <ul className="mt-1.5 space-y-1">
                  {rows.map((r) => (
                    <li
                      key={r.id}
                      className={cn(
                        "flex items-center justify-between gap-2 rounded-lg px-2 py-1.5 text-[12px]",
                        r.isPlayer ? "bg-white/15 font-semibold" : "bg-white/5",
                      )}
                    >
                      <span className="flex min-w-0 items-center gap-2">
                        <span
                          className="h-1.5 w-1.5 shrink-0 rounded-full"
                          style={{ background: r.color }}
                        />
                        <span className="truncate">{r.callsign}</span>
                        <span className="truncate text-[10px] uppercase tracking-[0.1em] text-white/45">
                          {r.isPlayer ? "you" : r.name}
                        </span>
                      </span>
                      <span className="shrink-0 font-mono text-[11px] text-white/80">
                        {r.kills} / {r.deaths} / {r.damage}
                      </span>
                    </li>
                  ))}
                </ul>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}