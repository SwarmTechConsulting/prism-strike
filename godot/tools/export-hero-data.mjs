// Export hero and mode data from the web app into JSON for the Godot client.
// Usage (from the repo root): node godot/tools/export-hero-data.mjs
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const game = path.join(root, "src/lib/game");
const out = path.join(root, "godot/data");

const heroes = await import(pathToFileURL(path.join(game, "heroes.js")).href);
const modes = await import(pathToFileURL(path.join(game, "modes.js")).href);

fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(
  path.join(out, "heroes.json"),
  JSON.stringify({ classes: heroes.CLASS_INFO, classOrder: heroes.CLASS_ORDER, heroes: heroes.HEROES }, null, 2) + "\n",
);
fs.writeFileSync(path.join(out, "modes.json"), JSON.stringify({ modes: [...modes.MODES, ...(modes.GODOT_MODES || [])] }, null, 2) + "\n");
console.log("Wrote godot/data/heroes.json and godot/data/modes.json");
