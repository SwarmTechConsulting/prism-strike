import { Link } from "@tanstack/react-router";
import { CAP, FOCUS } from "@/components/lobby/styles";
import { heroOf } from "./format";

export const INK = "#1A1430";
export const VIOLET = "#6D4BFF";
export const MUTED = "text-[#5a5278]";
export const RULE = "border-[#1A1430]/30";

export const BTN_SOLID = `inline-flex items-center justify-center gap-2 border border-[#1A1430] bg-[#1A1430] px-[26px] py-3 text-[12px] font-semibold uppercase tracking-[0.16em] text-[#F4F2FF] transition-[background-color,border-color] duration-200 hover:border-[#6D4BFF] hover:bg-[#6D4BFF] disabled:opacity-50 ${FOCUS}`;
export const BTN_LINE = `inline-flex items-center justify-center gap-2 border border-[#1A1430] bg-transparent px-[22px] py-[11px] text-[12px] font-semibold uppercase tracking-[0.16em] text-[#1A1430] transition-[background-color,color] duration-200 hover:bg-[#1A1430] hover:text-[#F4F2FF] disabled:opacity-50 ${FOCUS}`;

export function PageHead({ cap, title, children }) {
  return (
    <div className={`dusk-up border-b ${RULE} pb-8 pt-14`}>
      {cap && <span className={`${CAP} text-[#6D4BFF]`}>{cap}</span>}
      <h1 className="mt-4 font-display text-[40px] leading-[1.04] tracking-[-0.02em] sm:text-[64px]">{title}</h1>
      {children && <div className={`mt-4 max-w-[640px] text-[14.5px] leading-[1.7] ${MUTED}`}>{children}</div>}
    </div>
  );
}

export function SectionHead({ title, children, right }) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-4 border-b border-[#1A1430] pb-[14px]">
      <div>
        <h2 className="font-display text-[28px] leading-[1.1] sm:text-[36px]">{title}</h2>
        {children && <p className={`mt-2 max-w-[520px] text-[13px] leading-[1.6] ${MUTED}`}>{children}</p>}
      </div>
      {right}
    </div>
  );
}

/** A row of labelled figures, ruled like the lobby strip. */
export function StatStrip({ items }) {
  return (
    <div className={`grid grid-cols-2 border-b ${RULE} sm:grid-cols-4`}>
      {items.map(([label, value, note]) => (
        <div key={label} className={`border-r ${RULE} px-5 py-[18px] [&:nth-child(2n)]:border-r-0 sm:[&:nth-child(2n)]:border-r sm:[&:nth-child(4n)]:border-r-0`}>
          <b className="block text-[10px] font-semibold uppercase tracking-[0.2em] text-[#6D4BFF]">{label}</b>
          <span className="mt-1.5 block font-display text-[26px] leading-tight tabular-nums">{value}</span>
          {note && <span className={`block text-[11px] ${MUTED}`}>{note}</span>}
        </div>
      ))}
    </div>
  );
}

export function HeroTag({ id, size = "sm" }) {
  const hero = heroOf(id);
  return (
    <span className="inline-flex min-w-0 items-center gap-2">
      <span className={size === "sm" ? "h-2 w-2 shrink-0 rounded-full" : "h-3 w-3 shrink-0 rounded-full"} style={{ background: hero.color }} />
      <span className={`truncate font-display ${size === "sm" ? "text-[13px]" : "text-[17px]"}`}>{hero.callsign}</span>
    </span>
  );
}

const RESULT_TONE = {
  win: "bg-[#6D4BFF] text-white",
  loss: "bg-[#FF8FB1] text-[#1A1430]",
  draw: "bg-[#1A1430] text-[#F4F2FF]",
};

export function ResultChip({ result }) {
  return (
    <span className={`inline-block w-[46px] py-1 text-center text-[10px] font-semibold uppercase tracking-[0.12em] ${RESULT_TONE[result] || RESULT_TONE.draw}`}>
      {result || "—"}
    </span>
  );
}

export function Empty({ title, children }) {
  return (
    <div className={`mt-4 border border-dashed ${RULE} bg-white/40 px-6 py-10 text-center`}>
      <p className="font-display text-[20px]">{title}</p>
      {children && <div className={`mx-auto mt-2 max-w-[460px] text-[13px] leading-[1.6] ${MUTED}`}>{children}</div>}
    </div>
  );
}

export function PlayerLink({ id, name, className = "" }) {
  if (!id) return <span className={className}>{name}</span>;
  return (
    <Link to="/players/$id" params={{ id }} className={`${className} underline-offset-4 hover:text-[#6D4BFF] hover:underline ${FOCUS}`}>
      {name}
    </Link>
  );
}
