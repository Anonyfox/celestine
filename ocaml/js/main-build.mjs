import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, symlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../..', import.meta.url));
const run = (bin, args, opts = {}) =>
  execFileSync(bin, args, { cwd: root, encoding: 'utf8', ...opts });

export async function withMainBuild(use) {
  const sha = run('git', ['rev-parse', 'main']).trim();
  const temp = mkdtempSync(join(tmpdir(), 'celestine-main-'));
  try {
    const tar = run(
      'git',
      [
        'archive',
        sha,
        'src',
        'scripts/build-esm.mjs',
        'package.json',
        'package-lock.json',
        'tsconfig.json',
      ],
      { encoding: 'buffer', maxBuffer: 64 * 1024 * 1024 },
    );
    run('tar', ['-xf', '-', '-C', temp], { input: tar });
    if (
      readFileSync(join(temp, 'package-lock.json')).equals(
        readFileSync(join(root, 'package-lock.json')),
      )
    ) {
      symlinkSync(join(root, 'node_modules'), join(temp, 'node_modules'), 'dir');
    } else {
      run('npm', ['ci', '--no-audit', '--no-fund'], { cwd: temp });
    }
    run(process.execPath, ['scripts/build-esm.mjs'], { cwd: temp });
    return await use(temp, sha);
  } finally {
    rmSync(temp, { recursive: true, force: true });
  }
}
