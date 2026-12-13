import { useEffect, useRef, useState } from "react";
import { useNavigate } from "@tanstack/react-router";
import { GameEngine } from "@/lib/game/engine";
import { getHero, CLASS_INFO } from "@/lib/game/heroes";
import { getMode } from "@/lib/game/modes";
import { saveMatchResult } from "@/lib/game/saveMatch";
import Hud from "./Hud";
import MatchResults from "./MatchResults";
import { Button } from "@/components/ui/button";
import { MousePointer2, ArrowLeft, Zap } from "lucide-react";

export default function MatchScreen({ modeId, heroId }) {
  const navigate = useNavigate();
  const canvasRef = useRef(null);
  const engineRef = useRef(null);
  const [hud, setHud] = useState(null);
  const [results, setResults] = useState(null);
  const [saved, setSaved] = useState("idle");
  const [runId, setRunId] = useState(0);

  const hero = getHero(heroId);
  const mode = getMode(modeId);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return undefined;
    setResults(null);
    setSaved("idle");
    setHud(null);
    const engine = new GameEngine({
      canvas,
      modeId,
      heroId,
      onState: setHud,
      onEnd: setResults,
    });
    engineRef.current = engine;
    return () => {
      engine.dispose();
      engineRef.current = null;
    };
  }, [modeId, heroId, runId]);

  useEffect(() => {
    if (!results) return;
    let active = true;
    setSaved("saving");
    saveMatchResult(results)
      .then((res) => {
        if (active) setSaved(`saved:${res.xpGain}`);
      })
      .catch(() => {
        if (active) setSaved("error");
      });
    return () => { active = false; };
  }, [results]);

  return (
    <div className="relative h-[100dvh] w-full overflow-hidden bg-[#0b0616]">
      <canvas key={runId} ref={canvasRef} className="block h-full w-full" />

      {hud && <Hud hud={hud} />}

      {!results && hud && hud.paused && (
        <div className="absolute inset-0 z-10 flex items-center justify-center bg-[#0b0616]/70 px-4 backdrop-blur-md">
          <div className="w-full max-w-lg rounded-[26px] border border-white/10 bg-card p-6 text-center">
            <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-muted-foreground">
              {mode.name} · {CLASS_INFO[hero.className].name}
            </p>
            <h1 className="mt-1 font-display text-3xl font-extrabold tracking-tight">
              Deploying as {hero.callsign}
            </h1>
            <p className="mt-2 text-sm text-muted-foreground">
              Click below to lock your mouse and enter the arena. Esc releases the mouse.
            </p>

            <div className="mt-4 grid grid-cols-2 gap-2 text-left text-[11.5px] text-muted-foreground">
              {[
                ["WASD", "Move"],
                ["Mouse", "Aim · click to fire"],
                ["Space", "Jump"],
                ["Shift / Ctrl", "Sprint / crouch"],
                ["E or right click", hero.ability.name],
                ["Q", `${hero.ultimate.name} (ult)`],
                ["R", "Reload"],
                ["Health packs", "Walk over to heal"],
              ].map(([key, label]) => (
                <div key={key} className="flex items-center gap-2 rounded-lg bg-secondary/60 px-2.5 py-1.5">
                  <span className="rounded bg-foreground/85 px-1.5 py-0.5 font-mono text-[10px] font-bold text-background">
                    {key}
                  </span>
                  <span className="truncate">{label}</span>
                </div>
              ))}
            </div>

            <Button
              className="mt-5 w-full rounded-xl text-[15px] font-semibold"
              onClick={() => engineRef.current?.requestLock()}
            >
              <MousePointer2 className="mr-2 h-4 w-4" /> Enter the arena
            </Button>
            <button
              type="button"
              onClick={() => navigate({ to: "/" })}
              className="mt-3 inline-flex items-center gap-1.5 text-xs font-semibold text-muted-foreground hover:text-foreground"
            >
              <ArrowLeft className="h-3.5 w-3.5" /> Leave match
            </button>
          </div>
        </div>
      )}

      {results && (
        <MatchResults
          results={results}
          saved={saved}
          onPlayAgain={() => setRunId((n) => n + 1)}
          onLobby={() => navigate({ to: "/" })}
        />
      )}

      {!results && hud && !hud.paused && hud.ultReady && (
        <div className="pointer-events-none absolute left-1/2 top-[62%] -translate-x-1/2 rounded-full bg-amber-300/90 px-3 py-1 text-[11px] font-bold uppercase tracking-[0.14em] text-amber-950">
          <Zap className="mr-1 inline h-3 w-3" /> Ultimate ready · press Q
        </div>
      )}
    </div>
  );
}