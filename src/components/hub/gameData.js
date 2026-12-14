// Mirrors the PC game's modes (godot/scripts/modes) and maps (godot/scripts/maps/maps.gd).
export const GAME_MODES = [
  { id: "tdm", name: "Respawn Clash", tag: "Team deathmatch", text: "Respawn and keep fighting. First team to 25 eliminations wins." },
  { id: "control", name: "Prism Control", tag: "King of the hill", text: "Stand in the zone with no enemies on it to capture it, then hold it to bank points." },
  { id: "payload", name: "Prism Escort", tag: "Push the core", text: "One prism core rides a track through the middle. Stand next to it to push it into the enemy gate." },
  { id: "elim", name: "Elimination", tag: "One life per round", text: "No respawns. Wipe the other team to take the round; first to three rounds wins." },
];

export const GAME_MAPS = [
  {
    id: "lumen_terrace",
    name: "Lumen Terrace",
    tag: "Rooftop at twilight",
    color: "#67e8f9",
    image: "/media/map-lumen-terrace.jpg",
    text: "A white rooftop arena over a neon city. A skywalk on the west, a covered hall on the east and a prism monolith in the middle.",
  },
  {
    id: "halo_crescent",
    name: "Halo Crescent",
    tag: "Megastructure ring",
    color: "#c4b5fd",
    image: "/media/map-halo-crescent.jpg",
    text: "A curved terrace wrapped round an open light well, under giant white arches. Glass bridges cross to the hub; mind the drop.",
  },
  {
    id: "neon_vault",
    name: "Neon Vault",
    tag: "Indoor neon arena",
    color: "#ff4fd8",
    image: "/media/map-neon-vault.jpg",
    text: "An esports hall under neon rigs. A round stage in the middle, catwalks down both sides and the crowd behind the glass.",
  },
];

/** Key bindings from godot/project.godot. */
export const CONTROLS = [
  ["W A S D", "Move"],
  ["Mouse", "Look"],
  ["Space", "Jump"],
  ["Shift", "Sprint"],
  ["Ctrl / C", "Crouch"],
  ["Left mouse", "Fire"],
  ["Right mouse", "Aim"],
  ["R", "Reload"],
  ["E", "Ability"],
  ["Q", "Ultimate (when charged)"],
  ["Tab", "Scoreboard"],
  ["Esc", "Pause, settings, leave match"],
];

export const ROLE_ICON = { fighter: "◆", mage: "✦", healer: "✚" };
