// Lets plain Node run src/ modules: resolves the "@/" alias to src/.
import { register } from "node:module";
register("./alias-hooks.mjs", import.meta.url);
