// Measure replacement of the small-body kernel in a disposable copy of the full package.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { build } from 'esbuild';
import { gzipSync } from 'fflate';

const root = resolve('.');
const temp = fs.mkdtempSync(join(tmpdir(), 'celestine-dynamics-'));
const read = (p) => fs.readFileSync(join(temp, p), 'utf8');
const write = (p, v) => fs.writeFileSync(join(temp, p), v);
try {
  for (const name of ['ocaml', 'dune', 'dune-project', 'celestine.opam', 'LICENSE'])
    fs.cpSync(name, join(temp, name), { recursive: true });
  for (const name of ['node_modules', 'src', 'scripts'])
    fs.symlinkSync(join(root, name), join(temp, name));
  const run = (cmd, args, cwd = temp) => execFileSync(cmd, args, { cwd, stdio: 'pipe' });
  for (const model of ['fit', 'orbit']) {
    if (model === 'orbit') {
      for (const module of ['dynamics', 'seeds', 'queries'])
        fs.copyFileSync(
          join(temp, 'ocaml/bench/propagation/' + module + '.ml'),
          join(temp, 'ocaml/lib/' + module + '.ml'),
        );
      const trial = read('ocaml/bench/propagation/trial.ml').replaceAll('Celestine.Time', 'Time');
      write('ocaml/lib/propagated.ml', trial);
      write(
        'ocaml/lib/queries.ml',
        read('ocaml/lib/queries.ml').replaceAll('Celestine.Time', 'Time'),
      );
      write(
        'ocaml/lib/dune',
        read('ocaml/lib/dune').replace(
          '(private_modules',
          '(private_modules\n  dynamics seeds queries propagated',
        ),
      );
      let source = read('ocaml/lib/ephemeris.ml');
      const begin = source.indexOf('  let minor extensions series ='),
        end = source.indexOf('  match body with', begin);
      if (begin < 0 || end < begin) throw Error('small-body dispatch changed');
      source =
        source.slice(0, begin) +
        '  let minor i = (Lazy.force propagated) i jd in\n' +
        source.slice(end);
      for (const [i, name] of ['chiron', 'ceres', 'pallas', 'juno', 'vesta'].entries())
        source = source.replace(
          'minor Small_body_extensions.' + name + ' Small_body_series.' + name,
          'minor ' + (10 + i),
        );
      source = source
        .replace('let evaluate earth', 'let evaluate propagated earth')
        .replace(
          'fun body -> evaluate earth',
          'let propagated=lazy(Propagated.scan ~include_speed ~nutation:include_nutation 2.) in\n  fun body -> evaluate propagated earth',
        )
        .replace(
          '  evaluate\n',
          '  evaluate (lazy(Propagated.scan ~include_speed ~nutation:include_nutation 2.))\n',
        );
      write('ocaml/lib/ephemeris.ml', source);
      write(
        'ocaml/lib/propagated.ml',
        read('ocaml/lib/propagated.ml')
          .replace('let scan ?', 'let scan ?(include_speed=true) ?')
          .replace('Queries.observer nutation', 'Queries.observer ~include_speed nutation'),
      );
      write(
        'ocaml/lib/queries.ml',
        read('ocaml/lib/queries.ml')
          .replace('let observer nutation', 'let observer ~include_speed nutation')
          .replace(
            'Observation.at_tt ~include_nutation',
            'Observation.at_tt ~include_speed ~include_nutation',
          ),
      );
    }
    run(process.execPath, ['build.mjs'], join(temp, 'ocaml/js'));
    const {
      outputFiles: [out],
    } = await build({
      stdin: {
        contents: 'export * from "celestine/ephemeris"',
        resolveDir: join(temp, 'ocaml/js'),
      },
      platform: 'neutral',
      format: 'esm',
      bundle: true,
      minify: true,
      write: false,
    });
    run('dune', [
      'build',
      '--profile',
      'release',
      'ocaml/test/ephemeris_reader.exe',
      '--root',
      '.',
    ]);
    const exe = join(temp, '_build/default/ocaml/test/ephemeris_reader.exe');
    const sample = execFileSync(exe, [], {
      input: 'Pallas 2460000.75 true false\n',
      encoding: 'utf8',
    }).trim();
    run('strip', ['-o', join(temp, model), exe]);
    console.log(
      model,
      'full Ephemeris min/gzip',
      out.contents.length,
      gzipSync(out.contents, { level: 9, mtime: 0 }).length,
      'stripped native fixture reader',
      fs.statSync(join(temp, model)).size,
      'Pallas sample',
      sample,
    );
  }
} finally {
  fs.rmSync(temp, { recursive: true, force: true });
}
