import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Image } from "@/components/ui/image";
import { CLASS_INFO } from "@/lib/game/heroes";

function StatBar({ label, value, color }) {
  return (
    <div>
      <div className="flex items-center justify-between text-[11px] font-semibold uppercase tracking-[0.12em] text-muted-foreground">
        <span>{label}</span>
        <span className="text-foreground/70">{value}/10</span>
      </div>
      <div className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-secondary">
        <div
          className="h-full rounded-full transition-all duration-500"
          style={{ width: `${value * 10}%`, background: color }}
        />
      </div>
    </div>
  );
}

export default function HeroDetailDialog({ hero, open, onOpenChange, onSelect }) {
  if (!hero) return null;
  const cls = CLASS_INFO[hero.className];

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[88vh] overflow-y-auto sm:max-w-2xl">
        <div
          className="relative -mx-6 -mt-6 overflow-hidden px-6 pb-6 pt-8"
          style={{ background: `linear-gradient(135deg, ${hero.color}, ${hero.glow})` }}
        >
          <div className="absolute inset-0 bg-black/10" />
          <div className="relative flex items-center justify-between gap-4">
            <div>
              <p className="text-[11px] font-semibold uppercase tracking-[0.22em] text-white/85">
                {cls.name} · {hero.timeline}
              </p>
              <DialogTitle className="mt-1 font-display text-3xl font-extrabold tracking-tight text-white">
                {hero.callsign}
              </DialogTitle>
              <p className="text-sm text-white/85">
                {hero.name} · {hero.home}
              </p>
            </div>
            <Image
              src={hero.portrait}
              alt={`${hero.callsign} in pearl-white armour and chrome trim`}
              className="hidden h-[136px] w-[109px] shrink-0 border border-white/50 sm:block"
            />
          </div>
        </div>

        <DialogHeader className="space-y-2">
          <DialogDescription className="text-sm leading-relaxed text-muted-foreground">
            {hero.bio}
          </DialogDescription>
          <p className="border-l-2 pl-3 text-sm italic text-foreground/70" style={{ borderColor: hero.color }}>
            "{hero.quote}"
          </p>
        </DialogHeader>

        <div className="grid gap-3 sm:grid-cols-3">
          {[
            { label: "Weapon", data: hero.weapon, note: hero.weapon.detail },
            { label: "Ability", data: hero.ability, note: hero.ability.detail },
            { label: "Ultimate", data: hero.ultimate, note: hero.ultimate.detail },
          ].map((item) => (
            <div key={item.label} className="rounded-2xl border border-border/80 bg-secondary/50 p-3">
              <p className="text-[10px] font-semibold uppercase tracking-[0.16em] text-muted-foreground">
                {item.label}
              </p>
              <p className="mt-1 font-display text-sm font-bold leading-tight">{item.data.name}</p>
              <p className="mt-1 text-[11.5px] leading-snug text-muted-foreground">{item.note}</p>
            </div>
          ))}
        </div>

        <div className="grid gap-3 sm:grid-cols-3">
          <StatBar label="Impact" value={hero.stats.impact} color={hero.color} />
          <StatBar label="Mobility" value={hero.stats.mobility} color={hero.color} />
          <StatBar label="Support" value={hero.stats.support} color={hero.color} />
        </div>

        <Button
          className="w-full rounded-xl text-white"
          style={{ background: hero.color }}
          onClick={() => {
            onSelect(hero.id);
            onOpenChange(false);
          }}
        >
          Deploy as {hero.callsign}
        </Button>
      </DialogContent>
    </Dialog>
  );
}