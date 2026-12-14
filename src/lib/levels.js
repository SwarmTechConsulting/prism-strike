// Career levels: every 600 XP is one level. Shared by the hub server code and the pages.
export const XP_PER_LEVEL = 600;
export const levelForXp = (xp) => 1 + Math.floor((xp || 0) / XP_PER_LEVEL);
export const xpIntoLevel = (xp) => (xp || 0) % XP_PER_LEVEL;
