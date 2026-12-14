import { Link } from "@tanstack/react-router";
import { GAME_FOCUS } from "./HubChrome";

// Dark "game screen" building blocks for the home, download and guide pages.
// Colours and type follow the PC game's UI kit (godot/scripts/ui_kit.gd).
export const CYAN = "#67e8f9";
export const VIOLET = "#a78bfa";
export const GOLD = "#ffd166";

const BTN_BASE = `game-skew inline-flex items-center justify-center gap-3 font-game font-bold uppercase tracking-[0.1em] transition-[background-color,color,transform] duration-150 active:translate-y-px ${GAME_FOCUS}`;
export const BTN_PRIMARY = `${BTN_BASE} bg-[#7c3aed] px-9 py-4 text-[18px] text-white shadow-[0_0_40px_rgba(124,58,237,.45)] hover:bg-[#8b5cf6]`;
export const BTN_GHOST = `${BTN_BASE} border border-white/25 bg-white/5 px-7 py-3 text-[14px] text-white hover:bg-white/15`;

/** A button that is a router Link, an <a>, or a <button>, in one of the two game styles. */
export function GameButton({ to, href, primary, className = "", children, ...rest }) {
  const cls = `${primary ? BTN_PRIMARY : BTN_GHOST} ${className}`;
  if (to) return <Link to={to} className={cls} {...rest}>{children}</Link>;
  if (href) return <a href={href} className={cls} {...rest}>{children}</a>;
  return <button type="button" className={cls} {...rest}>{children}</button>;
}

export function Eyebrow({ children, color = CYAN, className = "" }) {
  return (
    <span className={`flex items-center gap-3 font-game text-[13px] font-semibold uppercase tracking-[0.2em] ${className}`} style={{ color }}>
      <span className="h-[2px] w-8" style={{ background: color }} />
      {children}
    </span>
  );
}

export function GameHeading({ eyebrow, title, children, right }) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-6">
      <div>
        {eyebrow && <Eyebrow>{eyebrow}</Eyebrow>}
        <h2 className="mt-3 font-game text-[34px] font-extrabold uppercase leading-none tracking-[0.02em] sm:text-[48px]">{title}</h2>
        {children && <p className="mt-3 max-w-[620px] text-[17px] leading-[1.55] text-white/65">{children}</p>}
      </div>
      {right}
    </div>
  );
}

export function GameSection({ id, children, className = "" }) {
  return (
    <section id={id} className={`mx-auto max-w-[1320px] scroll-mt-24 px-5 py-16 sm:px-10 sm:py-20 ${className}`}>
      {children}
    </section>
  );
}

export function Panel({ className = "", children, ...rest }) {
  return (
    <div className={`game-panel rounded-[4px] ${className}`} {...rest}>
      {children}
    </div>
  );
}

export function Kbd({ children }) {
  return (
    <kbd className="inline-flex min-w-[2em] items-center justify-center rounded-[3px] border border-[#ffd166]/60 bg-[#ffd166]/10 px-2 py-[2px] font-game text-[13px] font-semibold text-[#ffd166]">
      {children}
    </kbd>
  );
}

/** Inline code or a terminal command the reader may copy. */
export function Code({ children }) {
  return <code className="rounded-[3px] bg-black/40 px-[6px] py-[2px] font-mono text-[14px] text-[#67e8f9]">{children}</code>;
}

/** Numbered steps, game style. Each step is [title, body]. */
export function Steps({ steps, start = 1 }) {
  return (
    <ol className="space-y-5">
      {steps.map(([title, body], i) => (
        <li key={i} className="grid grid-cols-[44px_1fr] gap-4">
          <span className="game-skew flex h-9 items-center justify-center bg-[#7c3aed]/30 font-game text-[16px] font-bold text-[#c4b5fd]">
            {i + start}
          </span>
          <div className="pt-[3px]">
            <b className="block font-game text-[18px] font-bold leading-tight text-white">{title}</b>
            {body && <div className="mt-1 text-[16px] leading-[1.6] text-white/70">{body}</div>}
          </div>
        </li>
      ))}
    </ol>
  );
}

export function Callout({ tone = "info", title, children }) {
  const color = tone === "warn" ? GOLD : CYAN;
  return (
    <div className="border-l-[3px] bg-white/[.04] px-5 py-4" style={{ borderColor: color }}>
      {title && <b className="block font-game text-[15px] font-bold uppercase tracking-[0.08em]" style={{ color }}>{title}</b>}
      <div className="mt-1 text-[16px] leading-[1.6] text-white/75">{children}</div>
    </div>
  );
}
