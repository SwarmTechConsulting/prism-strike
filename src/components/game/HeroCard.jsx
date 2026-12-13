import { CLASS_INFO } from "@/lib/game/heroes";
import { cn } from "@/lib/utils";
import { Check, ChevronRight } from "lucide-react";

const initials = (hero) =>
  hero.name
    .split(" ")
    .map((part) => part[0])
    .join("")
    .slice(0, 2);

export default function HeroCard({ hero, selected, onSelect, onDetails }) {
  const cls = CLASS_INFO[hero.className];

  return (
    <div
      className={cn(
        "group relative flex flex-col overflow-hidden rounded-[26px] border bg-card transition-all duration-300",
        selected
          ? "-translate-y-1 border-transparent shadow-[0_28px_60px_-32px_rgba(28,12,58,0.65)]"
          : "border-border/80 hover:-translate-y-1 hover:shadow-[0_24px_50px_-34px_rgba(28,12,58,0.55)]",
      )}
      style={selected ? { boxShadow: `0 0 0 2px ${hero.color}, 0 28px 60px -32px rgba(28,12,58,0.6)` } : undefined}
    >
      <button
        type="button"
        onClick={() => onSelect(hero.id)}
        aria-label={`Select ${hero.callsign}`}
        className="absolute inset-0 z-10 rounded-[26px]"
      />
      <div
        className="pointer-events-none absolute -right-14 -top-16 h-44 w-44 rounded-full opacity-30 blur-2xl transition-opacity duration-500 group-hover:opacity-60"
        style={{ background: hero.color }}
      />

      <div className="relative p-5">
        <div className="flex items-start justify-between gap-3">
          <div
            className="flex h-14 w-14 items-center justify-center rounded-2xl font-display text-lg font-bold text-white shadow-inner"
            style={{ background: `linear-gradient(145deg, ${hero.color}, ${hero.glow})` }}
          >
            {initials(hero)}
          </div>
          <span
            className="rounded-full px-2.5 py-1 text-[10px] font-semibold uppercase tracking-[0.16em]"
            style={{ background: `${cls.color}1a`, color: cls.color }}
          >
            {cls.name}
          </span>
        </div>

        <p className="mt-4 font-display text-xl font-bold tracking-tight text-foreground">
          {hero.callsign}
        </p>
        <p className="text-sm text-muted-foreground">
          {hero.name} · {hero.timeline}
        </p>

        <div className="mt-4 space-y-1.5 text-xs text-muted-foreground">
          <p className="truncate">
            <span className="font-semibold text-foreground/70">Weapon:</span> {hero.weapon.name}
          </p>
          <p className="truncate">
            <span className="font-semibold text-foreground/70">Ultimate:</span> {hero.ultimate.name}
          </p>
        </div>
      </div>

      <div className="relative mt-auto flex items-center justify-between border-t border-border/70 px-5 py-3">
        <button
          type="button"
          onClick={() => onDetails(hero)}
          className="relative z-20 inline-flex items-center gap-1 text-xs font-semibold text-foreground/70 transition-colors hover:text-foreground"
        >
          Dossier
          <ChevronRight className="h-3.5 w-3.5" />
        </button>
        {selected ? (
          <span
            className="inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-[11px] font-semibold text-white"
            style={{ background: hero.color }}
          >
            <Check className="h-3 w-3" /> Selected
          </span>
        ) : (
          <span className="text-[11px] font-medium text-muted-foreground">Tap to pick</span>
        )}
      </div>
    </div>
  );
}