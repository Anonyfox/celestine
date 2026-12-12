// Public subpath entries: every ocaml/js/src/<name>.mjs (with <name>.d.ts beside it) is one
// subpath `celestine/<name>`. Internal entries (tests/bench only) are listed here and dropped at
// packaging (REWRITE.md module 13).
import { readdirSync } from 'node:fs';
import { resolve } from 'node:path';

export const internal = ['numerics', 'search'];
export const entries = Object.fromEntries(
  readdirSync(resolve(import.meta.dirname, 'src'))
    .filter((f) => f.endsWith('.mjs'))
    .sort()
    .map((f) => [f.slice(0, -4), `src/${f}`]),
);
