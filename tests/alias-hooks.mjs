import { pathToFileURL } from "node:url";
import { dirname, resolve as resolvePath } from "node:path";
import { fileURLToPath } from "node:url";

const SRC = resolvePath(dirname(fileURLToPath(import.meta.url)), "../src");

export async function resolve(spec, ctx, next) {
  if (spec.startsWith("@/")) {
    let p = `${SRC}/${spec.slice(2)}`;
    if (!/\.(js|jsx)$/.test(p)) p += ".js";
    return next(pathToFileURL(p).href, ctx);
  }
  return next(spec, ctx);
}
