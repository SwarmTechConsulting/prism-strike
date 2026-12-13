export const MODES = [
  {
    id: "tdm",
    name: "Respawn Clash",
    tagline: "Fast, loud, endless",
    icon: "swords",
    accent: "#ff5c8a",
    duration: 300,
    target: 25,
    respawns: true,
    description:
      "First team to 25 eliminations wins. If the five minute clock runs out, the higher score takes it.",
    rules: ["3 second respawns", "Health packs scattered on the field", "Ultimates charge from damage dealt"],
  },
  {
    id: "elim",
    name: "Elimination",
    tagline: "One life, one round",
    icon: "target",
    accent: "#8b5cf6",
    duration: 0,
    target: 3,
    respawns: false,
    description:
      "No respawns. Wipe the other team to take the round, and the first team to three rounds wins the match.",
    rules: ["Best of five rounds", "Round reset restores health", "Fallen heroes stay down"],
  },
  {
    id: "control",
    name: "Prism Control",
    tagline: "Hold the light",
    icon: "flag",
    accent: "#22d3ee",
    duration: 300,
    target: 100,
    respawns: true,
    description:
      "Stand inside the central prism zone to bank points. First to 100 points, or highest score at the clock.",
    rules: ["4 second respawns", "A contested zone scores nothing", "Zone control decides fights"],
  },
];

export const getMode = (id) => MODES.find((m) => m.id === id) || MODES[0];