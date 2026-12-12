# Aspects in the rewrite

The timings and sizes below record the module port. The [cross-module audit](OWNERSHIP.md) gives the later measurements after sharing calculations across callers.

`Celestine.Aspects` owns matching a pair, finding matches within or between sets,
and recognizing configurations of those matches. Both the native library and
the browser/server package run the OCaml algorithms. Neither needs a Julian
date or planetary model to analyze longitudes supplied by a caller.

```ts
import { AspectType, findAllAspects, findPatterns } from 'celestine/aspects';
import { chartAspects, chartSnapshot } from 'celestine/chart';
import { julianDate } from 'celestine/time';

const bodies = [
  { name: 'A', longitude: 0 },
  { name: 'B', longitude: 60 },
  { name: 'C', longitude: 210 },
];
const aspects = findAllAspects(bodies, {
  aspectTypes: [AspectType.Sextile, AspectType.Quincunx],
});
const yod = findPatterns(aspects)[0];

const chart = chartSnapshot(julianDate(2000, 1, 1, 12), { latitude: 51.5, longitude: 0 });
const natalAspects = chartAspects(chart);
```

## Contracts and migration

- A body has a user-supplied name and a finite longitude in degrees. Speed is
  optional, signed, and measured in the same time units for both bodies. Patterns
  identify bodies by exact name. Give distinct bodies distinct names.
- The catalogue contains all 14 aspect types. By default the five major types
  participate. Include quincunx to detect Yods. Orb boundaries are inclusive,
  including a zero orb for an exact match. The closest enabled match wins; ties
  use configuration order. Strength is an integer percentage. Equal-strength
  results stay in input-pair order.
- Applying means that absolute deviation is decreasing at the instant. Exact
  and equal-speed pairs report false. Missing speed or disabled phase reports
  null in JS and None in OCaml. The former one-day projection could jump over
  exactness. Small separations are no longer snapped to zero.
- Chart aspects use the snapshot's measured planet speeds. Transit aspects take
  TT, evaluate moving bodies once per epoch, and freeze the supplied natal
  points. Transit orbs retain the base and body allowances, including the
  additional degree for a natal point explicitly marked as a luminary or angle.
  Progressions take birth and target UT. Compare progressed bodies with each
  other or with fixed natal positions. The latter excludes the same named body.
  Solar-arc bodies share the directed Sun's motion. Changing the positive
  progression time scale cannot change the applying flag.
- All seven patterns are recognized. Detection uses undirected labeled edges.
  Duplicate or reversed copies retain the first record; self-edges are ignored.
  Pattern evidence in JS is the original aspect object. Family order stays
  Grand Cross, Kite, Mystic Rectangle, Grand Trine, T-Square, Yod, Stellium.
  Order within a family and within its body/evidence arrays may differ from
  main. A stellium is a connected group of three or more conjunction-linked
  bodies. A Grand Trine can yield multiple Kites at one vertex.
- Use `findAspectsBetween` for two independent lists, including equal-named
  bodies across lists. `calculateAspects` adds effective configuration, names
  and pair count. The root namespace, subpath, public aspect strings and
  individual pattern detectors are available in ESM, CJS and TypeScript.
  The preview omits the former generic filter, summary and formatting wrappers.
  Its public catalogue exposes the computational fields (type, angle, symbol
  and default orb). This is a smaller API than main. The new transit and
  progression calls return instantaneous aspects; event searching remains a
  separate operation.

## Verification

The shared pair and pattern fixtures live in `test/aspects/`. Native and JS
tests cover all seven families. An additional JS test checks all pattern
memberships against exhaustive assignments on 128 seeded seven-body graphs.
The accuracy comparison uses 1,750 fixed-point cases near conjunction, sextile,
square, trine and opposition, including retrograde motion and multiple turns.
JS and native matched every reference exactly. Main's largest separation or
deviation error on that grid was 0.000094414° (0.340″) and its applying flag
differed in 500 cases. This grid deliberately emphasizes crossings and wrap
boundaries; those counts are not an estimate of chart frequency.

## Performance and consumer size

Apple M5, macOS arm64, native OCaml 5.4.1, main `c71bcc7e9572`. Medians
in microseconds per set of 21 bodies (210 candidate pairs), over 32 deterministic
layouts and 12 interleaved rounds per runtime after warmup. The isolated pattern
workload starts with precomputed aspects. The combined workload includes their
construction and traversal. Each batch checks a result checksum. Native timing
occurs inside the worker. Ephemeris evaluation is outside these measurements.

| Workload | Main Node 20.20.2 | Rewrite Node 20 | Native | Main Node 24.14.1 | Rewrite Node 24 | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Pair detection | 24.905 | 11.686 | 4.824 | 24.700 | 10.374 | 4.868 |
| Pattern detection | 53.050 | 14.876 | 5.544 | 52.153 | 12.188 | 5.412 |
| Combined | 78.149 | 26.048 | 10.870 | 77.383 | 22.418 | 10.711 |

Neutral-platform browser bundles, minified bytes / deterministic gzip-9 bytes.

| Consumer | Main | Rewrite |
| --- | ---: | ---: |
| Full Aspects subpath | 12,089 / 3,900 | 13,593 / 5,127 |
| findAllAspects | 4,128 / 1,432 | 8,295 / 3,153 |
| findPatterns | 4,541 / 1,429 | 9,418 / 3,538 |

The rewrite buys CPU time with a per-call graph index and stable strength
buckets. It remains larger when shipped as JS. The public bundle has no
runtime package dependency or planetary coefficient tables.

From the repository root, run `npm run build`, `npm --prefix ocaml/js test`,
`node ocaml/js/accuracy-aspects.mjs`, `node ocaml/js/bench-aspects.mjs` and
`node ocaml/js/size-aspects.mjs --main`. Invoke the benchmark separately with
each Node executable. The accuracy and timing scripts build main in a temporary
directory without changing the checkout.
