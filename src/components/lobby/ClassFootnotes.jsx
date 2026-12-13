import { CLASS_INFO, CLASS_ORDER } from "@/lib/game/heroes";

const DOTS = { fighter: "#6D4BFF", mage: "#FF8FB1", healer: "#7fd6e8" };

export default function ClassFootnotes() {
  return (
    <section className="mb-[70px] mt-20 grid gap-8 border-t border-[#1A1430] pt-[26px] sm:grid-cols-3 sm:gap-0">
      {CLASS_ORDER.map((id, index) => {
        const cls = CLASS_INFO[id];
        return (
          <div
            key={id}
            className={`sm:border-r sm:border-[#1A1430]/30 sm:px-7 ${index === 0 ? "sm:pl-0" : ""} ${
              index === CLASS_ORDER.length - 1 ? "sm:border-r-0" : ""
            }`}
          >
            <h4 className="flex items-center gap-2.5 text-[11px] font-semibold uppercase tracking-[0.22em]">
              <span
                className="inline-block h-[9px] w-[9px] rounded-full"
                style={{ background: DOTS[id] }}
              />
              {cls.name}
            </h4>
            <p className="mt-3 text-[12px] leading-[1.7] text-[#5a5278]">{cls.summary}</p>
          </div>
        );
      })}
    </section>
  );
}