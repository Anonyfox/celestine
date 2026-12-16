// Module hooks for the coverage gate: the JS tests import the per-module test bundles
// (ocaml/js/dist/<module>.js); this resolves each to the published module graph (dist/<module>.js)
// where the package has it, so coverage counts every shipped file once.
import { existsSync } from 'node:fs';
import { fileURLToPath, pathToFileURL } from 'node:url';

const bundles = '/ocaml/js/dist/';
export async function resolve(specifier, context, next) {
  const result = await next(specifier, context);
  const url = result.url;
  const at = url.indexOf(bundles);
  if (!url.startsWith('file:') || at < 0) return result;
  const file = fileURLToPath(url);
  const published = file.replace(`${bundles}`, '/dist/');
  return existsSync(published) ? { ...result, url: pathToFileURL(published).href } : result;
}
