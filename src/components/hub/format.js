import { getHero } from "@/lib/game/heroes";

// Explicit locale and time zone, so the server render and the browser render match.
const NUM = new Intl.NumberFormat("en-GB");
const DATE = new Intl.DateTimeFormat("en-GB", { day: "2-digit", month: "short", year: "numeric", timeZone: "UTC" });

const MODE_NAMES = { tdm: "Respawn Clash", elim: "Elimination", control: "Prism Control", payload: "Prism Escort" };

export const fmtNum = (n) => NUM.format(Math.round(n || 0));
export const fmtDec = (n, digits = 1) => (Number.isFinite(n) ? n.toFixed(digits) : "0");
export const fmtPct = (r) => `${Math.round((r || 0) * 100)}%`;
export const fmtDate = (v) => (v && Number.isFinite(Date.parse(v)) ? DATE.format(new Date(v)) : "—");
export const fmtDuration = (s) => {
  const t = Math.max(0, Math.round(s || 0));
  return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, "0")}`;
};
export const kd = (kills, deaths) => fmtDec((kills || 0) / (deaths > 0 ? deaths : 1), 2);
export const titleCase = (id) =>
  String(id || "")
    .split(/[_\s-]+/)
    .filter(Boolean)
    .map((w) => w[0].toUpperCase() + w.slice(1))
    .join(" ");
export const modeName = (id) => MODE_NAMES[id] || titleCase(id) || "Match";
export const mapName = (id) => titleCase(id) || "Unknown arena";
export const heroOf = (id) => getHero(id);
export const winRate = (p) => (p?.matches_played ? (p.wins || 0) / p.matches_played : 0);
