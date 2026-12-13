import { CLASS_INFO } from "@/lib/game/heroes";
import { Zap, Timer, Users } from "lucide-react";

const fmtTime = (seconds) => {
  const s = Math.max(0, Math.floor(seconds));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
};

function TeamScore({ label, value, color, align = "left" }) {
  return (
    <div className={align === "right" ? "text-right" : "text-left"}>
      <p className="text-[10px] font-semibold uppercase tracking-[0.2em] text-white/60">{label}</p>
      <p className="font-display text-3xl font-extrabold leading-none" style={{ color }}>
        {value}
      </p>
    </div>
  );
}

export default function Hud({ hud }) {
  const hpPct = Math.max(0, Math.min(100, (hud.hp / hud.maxHp) * 100));
  const cls = CLASS_INFO[hud.hero.className];
  const low = hud.hp / hud.maxHp < 0.35;

  return (
    <div className="pointer-events-none absolute inset-0 select-none font-body text-white">
      {/* damage vignette */}
      <div
        className="absolute inset-0 transition-opacity duration-200"
        style={{
          opacity: hud.hurtAmount,
          background:
            "radial-gradient(circle at 50% 50%, rgba(255,0,60,0) 42%, rgba(255,20,60,0.55) 100%)",
        }}
      />

      {/* top bar */}
      <div className="absolute left-1/2 top-4 flex -translate-x-1/2 items-center gap-6 rounded-2xl bg-black/35 px-6 py-3 backdrop-blur-md">
        <TeamScore label="Blue" value={hud.scores.blue} color="#8fd6ff" />
        <div className="text-center">
          <p className="text-[10px] font-semibold uppercase tracking-[0.22em] text-white/60">
            {hud.modeName}
          </p>
          <p className="flex items-center justify-center gap-1.5 font-display text-xl font-bold">
            <Timer className="h-4 w-4 text-white/70" />
            {hud.mode === "elim" ? `Round ${hud.roundNumber}` : fmtTime(hud.timeLeft)}
          </p>
          {hud.mode === "elim" ? (
            <div className="mt-1 flex items-center justify-center gap-1">
              {[0, 1, 2].map((i) => (
                <span
                  key={i}
                  className="h-1.5 w-4 rounded-full"
                  style={{
                    background:
                      i < hud.roundWins.blue
                        ? "#8fd6ff"
                        : i < hud.roundWins.blue + hud.roundWins.red
                          ? "#ff8fb1"
                          : "rgba(255,255,255,0.25)",
                  }}
                />
              ))}
            </div>
          ) : (
            <p className="mt-0.5 text-[10px] uppercase tracking-[0.16em] text-white/45">
              first to {hud.target}
            </p>
          )}
        </div>
        <TeamScore label="Red" value={hud.scores.red} color="#ff8fb1" align="right" />
      </div>

      {/* objective */}
      {hud.mode === "control" && (
        <div className="absolute left-1/2 top-28 -translate-x-1/2 rounded-full bg-black/35 px-4 py-1.5 text-[11px] font-semibold uppercase tracking-[0.16em] backdrop-blur-md">
          <span className="inline-flex items-center gap-2">
            <Users className="h-3.5 w-3.5" />
            <span style={{ color: "#8fd6ff" }}>{hud.zone.blue}</span>
            <span className="text-white/40">zone</span>
            <span style={{ color: "#ff8fb1" }}>{hud.zone.red}</span>
          </span>
        </div>
      )}

      {/* kill feed */}
      <div className="absolute right-4 top-4 flex w-64 flex-col gap-1.5">
        {hud.killFeed.map((entry) => (
          <div
            key={entry.id}
            className="flex items-center justify-end gap-2 rounded-lg bg-black/40 px-2.5 py-1.5 text-[11px] backdrop-blur-sm"
          >
            <span
              className="font-semibold"
              style={{ color: entry.killerTeam === "blue" ? "#8fd6ff" : entry.killerTeam === "red" ? "#ff8fb1" : "#fff" }}
            >
              {entry.killerHero || entry.killer}
            </span>
            <span className="text-white/40">✕</span>
            <span className="font-semibold" style={{ color: entry.color }}>
              {entry.victimHero || entry.victim}
            </span>
          </div>
        ))}
      </div>

      {/* crosshair + hitmarker */}
      <div className="absolute left-1/2 top-1/2 h-6 w-6 -translate-x-1/2 -translate-y-1/2">
        <span className="absolute left-1/2 top-1/2 h-1 w-1 -translate-x-1/2 -translate-y-1/2 rounded-full bg-white/90" />
        <span className="absolute left-1/2 top-0 h-1.5 w-[2px] -translate-x-1/2 bg-white/80" />
        <span className="absolute bottom-0 left-1/2 h-1.5 w-[2px] -translate-x-1/2 bg-white/80" />
        <span className="absolute left-0 top-1/2 h-[2px] w-1.5 -translate-y-1/2 bg-white/80" />
        <span className="absolute right-0 top-1/2 h-[2px] w-1.5 -translate-y-1/2 bg-white/80" />
        {hud.hit > 0 && (
          <span key={hud.hit} className="hit-marker absolute inset-0 flex items-center justify-center">
            <span className="text-lg font-bold text-[#ffe066]">✕</span>
          </span>
        )}
      </div>

      {/* health */}
      <div className="absolute bottom-5 left-5 w-72 rounded-2xl bg-black/35 p-4 backdrop-blur-md">
        <div className="flex items-end justify-between">
          <div>
            <p className="text-[10px] font-semibold uppercase tracking-[0.18em] text-white/60">
              {hud.hero.callsign} · {cls.name}
            </p>
            <p className="font-display text-3xl font-extrabold leading-none">
              {hud.hp}
              <span className="ml-1 text-sm font-semibold text-white/50">/ {hud.maxHp}</span>
            </p>
          </div>
          {hud.shield > 0 && (
            <span className="rounded-full bg-cyan-400/20 px-2 py-0.5 text-[11px] font-bold text-cyan-200">
              +{hud.shield}
            </span>
          )}
        </div>
        <div className="mt-2 h-2 overflow-hidden rounded-full bg-white/15">
          <div
            className={`h-full rounded-full transition-all duration-150 ${low ? "animate-pulse" : ""}`}
            style={{
              width: `${hpPct}%`,
              background: low
                ? "linear-gradient(90deg,#ff4d6d,#ff9d2f)"
                : "linear-gradient(90deg,#22d3a8,#a3e635)",
            }}
          />
        </div>
      </div>

      {/* abilities */}
      <div className="absolute bottom-5 left-1/2 flex -translate-x-1/2 items-end gap-3">
        <div className="relative h-16 w-16 overflow-hidden rounded-2xl border border-white/20 bg-black/40 backdrop-blur-md">
          <div
            className="absolute inset-x-0 bottom-0 bg-white/15 transition-all duration-200"
            style={{ height: `${(1 - hud.abilityCd / hud.abilityMax) * 100}%` }}
          />
          <div className="relative flex h-full flex-col items-center justify-center">
            <span className="text-[9px] font-bold uppercase tracking-wider text-white/60">E</span>
            <span className="font-display text-[11px] font-bold leading-tight">
              {hud.abilityCd > 0 ? Math.ceil(hud.abilityCd) : hud.abilityName.split(" ")[0]}
            </span>
          </div>
        </div>
        <div
          className="relative h-20 w-20 overflow-hidden rounded-2xl border-2 bg-black/40 backdrop-blur-md"
          style={{
            borderColor: hud.ultReady ? "#ffe066" : "rgba(255,255,255,0.2)",
            boxShadow: hud.ultReady ? "0 0 24px rgba(255,224,102,0.55)" : "none",
          }}
        >
          <div
            className="absolute inset-x-0 bottom-0 transition-all duration-200"
            style={{
              height: `${hud.ult}%`,
              background: hud.ultReady
                ? "linear-gradient(0deg,#ffd166,#ff5c8a)"
                : "linear-gradient(0deg,rgba(139,92,246,0.85),rgba(34,211,238,0.5))",
            }}
          />
          <div className="relative flex h-full flex-col items-center justify-center">
            <Zap className={`h-4 w-4 ${hud.ultReady ? "text-white" : "text-white/70"}`} />
            <span className="font-display text-[11px] font-extrabold">{hud.ultReady ? "READY" : `${hud.ult}%`}</span>
            <span className="text-[8px] font-bold uppercase tracking-wider text-white/60">Q</span>
          </div>
        </div>
      </div>

      {/* ammo */}
      <div className="absolute bottom-5 right-5 w-52 rounded-2xl bg-black/35 p-4 text-right backdrop-blur-md">
        <p className="text-[10px] font-semibold uppercase tracking-[0.16em] text-white/60">
          {hud.weapon}
        </p>
        <p className="font-display text-3xl font-extrabold leading-none">
          {hud.ammo}
          <span className="ml-1 text-sm font-semibold text-white/50">/ {hud.ammoMax}</span>
        </p>
        {hud.reloading ? (
          <div className="mt-2 h-1.5 overflow-hidden rounded-full bg-white/15">
            <div
              className="h-full rounded-full bg-amber-300"
              style={{ width: `${hud.reloadPct * 100}%` }}
            />
          </div>
        ) : (
          <p className="mt-1 text-[10px] uppercase tracking-[0.16em] text-white/40">R to reload</p>
        )}
      </div>

      {/* respawn */}
      {!hud.alive && !hud.ended && (
        <div className="absolute inset-0 flex items-center justify-center bg-black/45 backdrop-blur-sm">
          <div className="text-center">
            <p className="font-display text-3xl font-extrabold tracking-tight">Eliminated</p>
            <p className="mt-1 text-sm text-white/70">
              {hud.mode === "elim" ? "Waiting for the round to reset" : `Respawning in ${hud.respawnIn}`}
            </p>
          </div>
        </div>
      )}

      {/* round break */}
      {hud.roundOver && (
        <div className="absolute left-1/2 top-1/2 -translate-x-1/2 -translate-y-1/2 rounded-2xl bg-black/55 px-8 py-5 text-center backdrop-blur-md">
          <p className="font-display text-2xl font-extrabold">
            Round {hud.roundNumber} complete
          </p>
          <p className="mt-1 text-sm text-white/70">
            {hud.roundWins.blue} — {hud.roundWins.red} · next round in {hud.roundResetIn}
          </p>
        </div>
      )}
    </div>
  );
}