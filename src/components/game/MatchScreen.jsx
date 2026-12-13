import { useEffect, useRef, useState } from "react";
import { useNavigate } from "@tanstack/react-router";
import { GameEngine } from "@/lib/game/engine";
import { getHero, CLASS_INFO } from "@/lib/game/heroes";
import { getMode } from "@/lib/game/modes";
import { saveMatchResult } from "@/lib/game/saveMatch";
import Hud from "./Hud";
import MatchResults from "./MatchResults";
import Scoreboard from "./Scoreboard";
import { Button } from "@/components/ui/button";
import { Slider } from "@/components/ui/slider";
import { Switch } from "@/components/ui/switch";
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
      {hud && hud.scoreboard && !results && <Scoreboard hud={hud} />}

      {!results && hud && hud.paused && (
        <div className="absolute inset-0 z-10 flex items-center justify-center overflow-y-auto bg-[#0b0616]/70 px-4 py-8 backdrop-blur-md">
          <div className="my-auto w-full max-w-2xl rounded-[26px] border border-white/10 bg-card p-6">
            <div className="text-center">
              <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-muted-foreground">
                {mode.name} · {CLASS_INFO[hero.className].name}
              </p>
              <h1 className="mt-1 font-display text-3xl font-extrabold tracking-tight">
                Deploying as {hero.callsign}
              </h1>
              <p className="mt-2 text-sm text-muted-foreground">
                Click below to lock your mouse and enter the arena. Esc releases the mouse and
                pauses.
              </p>
            </div>

            <div className="mt-5 grid gap-4 sm:grid-cols-[1.2fr_0.8fr]">
              <div className="grid grid-cols-1 gap-1.5 text-left text-[11.5px] text-muted-foreground sm:grid-cols-2">
                {[
                  ["WASD / Arrows", "Move"],
                  ["Mouse", "Aim"],
                  ["Left click", "Fire"],
                  ["Right click", "Aim down sights"],
                  ["Space", "Jump"],
                  ["Shift", "Sprint"],
                  ["Ctrl / C", "Crouch"],
                  ["R", "Reload"],
                  ["E", hero.ability.name],
                  ["Q", hero.ultimate.name],
                  ["F / middle", "Melee"],
                  ["Tab", "Scoreboard"],
                ].map(([key, label]) => (
                  <div
                    key={key}
                    className="flex items-center gap-2 rounded-lg bg-secondary/60 px-2.5 py-1.5"
                  >
                    <span className="shrink-0 rounded bg-foreground/85 px-1.5 py-0.5 font-mono text-[10px] font-bold text-background">
                      {key}
                    </span>
                    <span className="truncate">{label}</span>
                  </div>
                ))}
              </div>

              <div className="space-y-4 rounded-2xl bg-secondary/60 p-4">
                <div>
                  <div className="flex items-center justify-between text-[10px] font-semibold uppercase tracking-[0.12em] text-muted-foreground">
                    <span>Mouse sensitivity</span>
                    <span className="text-foreground/70">
                      {(hud.settings?.sensitivity ?? 1).toFixed(2)}×
                    </span>
                  </div>
                  <Slider
                    className="mt-2"
                    min={0.4}
                    max={2.4}
                    step={0.05}
                    value={[hud.settings?.sensitivity ?? 1]}
                    onValueChange={([value]) =>
                      engineRef.current?.updateSettings({ sensitivity: value })
                    }
                  />
                </div>
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[10px] font-semibold uppercase tracking-[0.12em] text-muted-foreground">
                    Invert mouse Y
                  </span>
                  <Switch
                    checked={Boolean(hud.settings?.invertY)}
                    onCheckedChange={(checked) =>
                      engineRef.current?.updateSettings({ invertY: checked })
                    }
                  />
                </div>
                <p className="text-[11px] leading-relaxed text-muted-foreground">
                  Health packs heal on pickup. Your ultimate charges as you deal damage.
                </p>
              </div>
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