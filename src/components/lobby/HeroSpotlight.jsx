import { Image } from "@/components/ui/image";
import { ART, BTN, CAP, STRIP, STRIP_CELL, STRIP_LABEL, STRIP_VALUE } from "./styles";

const NOTES = ["Mouse aim · pointer lock", "WASD · Space · Shift", "Q for ultimate"];

export default function HeroSpotlight({ hero, mode, onDeploy }) {
  const tags = [
    ["Now deploying", hero.callsign],
    ["Mode", mode.name],
    ["Team", "3 vs 3 · bots fill"],
  ];
  const strip = [
    ["Health", hero.hp],
    ["Weapon", hero.weapon.name],
    ["Ult", hero.ultimate.name],
    ["Mode", mode.name],
  ];

  return (
    <section className="dusk-up pt-16 text-center">
      <span className={`${CAP} text-[#6D4BFF]`}>Season one · Sunshine protocol</span>

      <h1 className="mx-auto mt-[26px] max-w-[1000px] font-display text-[42px] leading-[1.02] tracking-[-0.025em] sm:text-[64px] lg:text-[96px]">
        Six heroes, three classes,
        <br />
        one <em className="text-[#6D4BFF]">very loud</em> arena.
      </h1>

      <p className="mx-auto mt-[26px] max-w-[620px] text-[15px] leading-[1.7] text-[#4a4268]">
        A three versus three hero shooter set in bright, wide-open arenas. Pick a Fighter, a Mage or
        a Healer, let bots fill the other five slots, and charge an ultimate that rewrites the fight.
      </p>

      <div className="mt-[30px] flex flex-wrap items-center justify-center gap-[22px]">
        <button type="button" onClick={onDeploy} className={BTN}>
          Deploy as {hero.callsign}
        </button>
        <span className="text-[11px] tracking-[0.08em] text-[#6a6288]">
          {mode.name} · {hero.weapon.name}
        </span>
      </div>

      <div className="mt-[22px] flex flex-wrap justify-center gap-x-9 gap-y-3">
        {NOTES.map((note) => (
          <span
            key={note}
            className="border-t border-[#1A1430]/30 pt-2 text-[11px] uppercase tracking-[0.14em] text-[#5a5278]"
          >
            {note}
          </span>
        ))}
      </div>

      <div
        className="relative mt-11 h-[260px] border border-[#1A1430]/30 sm:h-[420px]"
        style={{ animation: "dusk-up 1.2s 0.3s ease-out both" }}
      >
        <Image
          src={ART.banner}
          alt="Arena at dusk with long violet light"
          className="h-full w-full"
        />
        <div className="absolute -bottom-px left-3 flex flex-wrap sm:left-5">
          {tags.map(([label, value]) => (
            <div
              key={label}
              className="-mr-px border border-[#1A1430]/30 border-b-0 bg-[#F4F2FF] px-4 py-[14px] sm:px-6"
            >
              <b className="block text-[9px] font-semibold uppercase tracking-[0.22em] text-[#6D4BFF]">
                {label}
              </b>
              <span className="font-display text-[17px] sm:text-[19px]">{value}</span>
            </div>
          ))}
        </div>
      </div>

      <div className={STRIP}>
        {strip.map(([label, value]) => (
          <div key={label} className={`${STRIP_CELL} text-left`}>
            <b className={STRIP_LABEL}>{label}</b>
            <span className={STRIP_VALUE}>{value}</span>
          </div>
        ))}
      </div>
    </section>
  );
}