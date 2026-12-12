import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

// The test build produces the executable once. Parallel suites only read it.
const reader = fileURLToPath(new URL('../../_build/default/ocaml/test/fixture_reader.exe', import.meta.url));

export function nativeSamples(measure, dates) {
  const output = execFileSync(reader, [measure], {
    input: dates.join('\n') + '\n',
    encoding: 'utf8',
  });
  return output.trimEnd().split('\n').map(Number);
}
