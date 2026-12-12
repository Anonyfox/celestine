// Run the repository's Time and Zodiac suites against the public rewrite package. Keep
// each suite's original URL so its independent reference fixtures still resolve.
import { build } from 'esbuild';
import { execFileSync } from 'node:child_process';
import { mkdtemp, readdir, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const dir = await mkdtemp(join(tmpdir(), 'celestine-reference-'));
try {
  const tests = [];
  for (const module of ['time', 'zodiac', 'chart']) {
    const source = new URL(`../../src/${module}/`, import.meta.url);
    const dist = fileURLToPath(new URL(`./dist/${module}.js`, import.meta.url));
    const files =
      module === 'chart'
        ? ['chart.test.ts', 'aspect-types.test.ts', 'reference-data/celebrity-charts.test.ts']
        : (await readdir(source)).filter((name) => name.endsWith('.test.ts'));
    for (const name of files) {
      const file = new URL(name, source);
      const outfile = join(dir, module + '-' + name.replaceAll('/', '-').replace(/\.ts$/, '.mjs'));
      await build({
        entryPoints: [fileURLToPath(file)],
        outfile,
        bundle: true,
        platform: 'node',
        format: 'esm',
        define: { 'import.meta.url': JSON.stringify(file.href) },
        plugins: [
          {
            name: `test-built-${module}-package`,
            setup(build) {
              build.onResolve(
                {
                  filter:
                    module === 'chart' ? /^(?:\.\.?\/chart|\.\/constants)\.js$/ : /^\.\/.*\.js$/,
                },
                () => ({ path: dist, external: true }),
              );
            },
          },
        ],
      });
      tests.push(outfile);
    }
  }
  execFileSync(process.execPath, ['--test', ...tests], { stdio: 'inherit' });
} finally {
  await rm(dir, { recursive: true, force: true });
}
