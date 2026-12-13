import { Image } from "@/components/ui/image";
import { ART, FOCUS } from "./styles";

export default function ModeSection({ modes, modeId, onSelect }) {
  return (
    <section className="pt-20">
      <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#1A1430] pb-[18px]">
        <h2 className="font-display text-[32px] leading-[1.1] sm:text-[48px]">Choose a mode</h2>
        <p className="max-w-[340px] text-[13px] leading-[1.6] text-[#5a5278] sm:text-right">
          Short, bright and loud. Every match feeds your career record.
        </p>
      </div>

      <div className="mt-[30px] grid gap-8 sm:grid-cols-3 sm:gap-0">
        {modes.map((mode, index) => {
          const selected = mode.id === modeId;
          return (
            <button
              key={mode.id}
              type="button"
              onClick={() => onSelect(mode.id)}
              className={`text-left sm:border-r sm:border-[#1A1430]/30 sm:px-7 sm:first:pl-0 sm:last:border-r-0 sm:last:pr-0 ${FOCUS}`}
            >
              <Image
                src={ART.modes[index]}
                alt={`${mode.name} arena`}
                className="aspect-[4/3] w-full border border-[#1A1430]/30"
              />
              <span className="mt-5 block text-[11px] font-semibold uppercase tracking-[0.22em] text-[#6D4BFF]">
                {mode.tagline}
              </span>
              <span
                className={`mt-2 block font-display text-[34px] leading-[1.1] ${
                  selected ? "text-[#6D4BFF]" : "text-[#1A1430]"
                }`}
              >
                {mode.name}
              </span>
              <span className="mt-2.5 block text-[13px] leading-[1.6] text-[#5a5278]">
                {mode.description}
              </span>
              <span className="mt-3 block text-[10px] uppercase tracking-[0.16em] text-[#8a82a8]">
                {mode.rules.join(" · ")}
              </span>
            </button>
          );
        })}
      </div>
    </section>
  );
}