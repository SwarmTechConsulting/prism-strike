import { cn } from "@/lib/utils";
import { Swords, Target, Flag } from "lucide-react";

const ICONS = { swords: Swords, target: Target, flag: Flag };

export default function ModeCard({ mode, selected, onSelect }) {
  const Icon = ICONS[mode.icon] || Swords;

  return (
    <button
      type="button"
      onClick={() => onSelect(mode.id)}
      className={cn(
        "group relative overflow-hidden rounded-[24px] border p-5 text-left transition-all duration-300",
        selected
          ? "border-transparent bg-card shadow-[0_26px_60px_-34px_rgba(28,12,58,0.6)]"
          : "border-border/80 bg-card/60 hover:-translate-y-0.5 hover:bg-card",
      )}
      style={selected ? { boxShadow: `0 0 0 2px ${mode.accent}, 0 26px 60px -34px rgba(28,12,58,0.55)` } : undefined}
    >
      <div className="flex items-center gap-3">
        <span
          className="flex h-10 w-10 items-center justify-center rounded-xl text-white"
          style={{ background: `linear-gradient(145deg, ${mode.accent}, ${mode.accent}b3)` }}
        >
          <Icon className="h-5 w-5" />
        </span>
        <div>
          <p className="font-display text-base font-bold leading-tight">{mode.name}</p>
          <p className="text-[11px] uppercase tracking-[0.14em] text-muted-foreground">
            {mode.tagline}
          </p>
        </div>
      </div>
      <p className="mt-3 text-sm leading-relaxed text-muted-foreground">{mode.description}</p>
      <div className="mt-3 flex flex-wrap gap-1.5">
        {mode.rules.map((rule) => (
          <span
            key={rule}
            className="rounded-full bg-secondary px-2.5 py-1 text-[10.5px] font-medium text-secondary-foreground"
          >
            {rule}
          </span>
        ))}
      </div>
    </button>
  );
}