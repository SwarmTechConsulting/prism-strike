import { Image } from "@/components/ui/image";
import { CLASS_INFO, CLASS_ORDER } from "@/lib/game/heroes";
import { FOCUS } from "./styles";

export default function RosterSection({
  roster,
  heroId,
  classFilter,
  onFilter,
  onSelect,
  onDossier,
}) {
  const filters = [{ id: "all", name: "All" }, ...CLASS_ORDER.map((id) => CLASS_INFO[id])];

  return (
    <section className="pt-20">
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#1A1430] pb-[18px]">
        <div>
          <h2 className="font-display text-[32px] leading-[1.1] sm:text-[48px]">The roster</h2>
          <p className="mt-2.5 max-w-[340px] text-[13px] leading-[1.6] text-[#5a5278]">
            Six heroes, two per class, pulled from six different centuries.
          </p>
        </div>
        <div className="flex flex-wrap gap-1.5">
          {filters.map((filter) => (
            <button
              key={filter.id}
              type="button"
              onClick={() => onFilter(filter.id)}
              className={`border px-4 py-[9px] text-[11px] font-semibold uppercase tracking-[0.16em] transition-[background-color,color] duration-200 ${FOCUS} ${
                classFilter === filter.id
                  ? "border-[#1A1430] bg-[#1A1430] text-[#F4F2FF]"
                  : "border-transparent bg-transparent text-[#5a5278] hover:text-[#1A1430]"
              }`}
            >
              {filter.name}
            </button>
          ))}
        </div>
      </div>

      <div className="mt-2.5">
        {roster.map((hero, index) => {
          const selected = hero.id === heroId;
          return (
            <details key={hero.id} open={selected} className="border-b border-[#1A1430]/30">
              <summary
                onClick={(event) => {
                  event.preventDefault();
                  onSelect(hero.id);
                }}
                className={`dusk-marker-none grid cursor-pointer grid-cols-[36px_1fr] items-center gap-x-4 gap-y-1 py-[22px] transition-colors duration-200 hover:bg-white/45 sm:grid-cols-[70px_1.3fr_1.2fr_1.5fr_120px] sm:gap-5 ${FOCUS}`}
              >
                <span className="font-display text-[26px] text-[#6D4BFF] sm:text-[30px]">
                  {String(index + 1).padStart(2, "0")}
                </span>
                <span className="font-display text-[24px] tracking-[-0.02em] sm:text-[36px]">
                  {hero.callsign}
                </span>
                <span className="col-start-2 text-[13px] text-[#5a5278] sm:col-start-auto">
                  {hero.name} · {hero.timeline}
                </span>
                <span className="col-start-2 text-[12px] leading-[1.7] text-[#5a5278] sm:col-start-auto">
                  <b className="font-semibold text-[#1A1430]">Weapon:</b> {hero.weapon.name}
                  <br />
                  <b className="font-semibold text-[#1A1430]">Ultimate:</b> {hero.ultimate.name}
                </span>
                <span
                  className={`col-start-2 justify-self-start text-[11px] uppercase tracking-[0.14em] sm:col-start-auto sm:justify-self-end ${
                    selected
                      ? "bg-[#6D4BFF] px-3 py-1.5 text-center text-white"
                      : "text-[#5a5278]"
                  }`}
                >
                  {selected ? "Selected" : "Tap to pick"}
                </span>
              </summary>

              {selected && (
                <div className="dusk-det grid items-center gap-6 pb-[30px] sm:grid-cols-[220px_1fr_auto] sm:pl-[90px]">
                  <Image
                    src={hero.portrait}
                    alt={`${hero.callsign} in pearl-white armour and chrome trim`}
                    className="aspect-[4/5] w-[220px] border border-[#1A1430]/30"
                  />
                  <p className="text-[12.5px] leading-[1.7] text-[#4a4268]">{hero.bio}</p>
                  <button
                    type="button"
                    onClick={() => onDossier(hero)}
                    className={`justify-self-start border-b border-[#6D4BFF] pb-[3px] text-[11px] font-semibold uppercase tracking-[0.18em] text-[#6D4BFF] ${FOCUS}`}
                  >
                    Dossier
                  </button>
                </div>
              )}
            </details>
          );
        })}
      </div>
    </section>
  );
}