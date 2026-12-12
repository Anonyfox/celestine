# Natal charts

`Celestine.Natal.calculate` and `calculateChart` from `celestine/chart` calculate a complete chart from a civil birth time, an explicit UTC offset in hours east of Greenwich and a geographic location in degrees. There are no runtime dependencies or clock, timezone-database or network lookups.

```ts
import { calculateChart } from 'celestine/chart';

const chart = calculateChart({
  year: 2000, month: 1, day: 1, hour: 12, minute: 0,
  timezone: 0, latitude: 51.4769, longitude: 0.0005,
}, { houseSystem: 'placidus', includeNodes: 'both' });

chart.angles.ascendant.formatted;
chart.planets[0].house;
chart.aspects.byBody.Sun;
chart.calculated.tt;
```

```ocaml
open Celestine

let birth = Natal.{
  calendar = Time.{ year=2000; month=1; day=1; hour=12.; minute=0.; second=0. };
  timezone=0.; latitude=51.4769; longitude=0.0005
}
let chart = Natal.calculate ~options:{ Natal.defaults with nodes = `both } birth
let ascendant = chart.angles.ascendant.formatted
```

## Contents and conventions

* Defaults include the ten major bodies, Chiron, Ceres, Pallas, Juno and Vesta, true nodes, mean Lilith, Fortune and Spirit, major aspects and patterns. Chiron and the four asteroids can be selected independently. Node and Lilith modes each support mean, true, both or neither. Nodes, Lilith and lots have their own collections. North nodes and Lilith participate in aspects with their computed speeds. South nodes and lots are excluded from the aspect set.
* Time resolves UT and TT once. A numeric ΔT in seconds overrides the model, including zero. JS also accepts a callback, called once with UT. A chart reports both scales. The legacy `calculated.julianDate` and `julianCenturies` are UT. Planetary positions are apparent geocentric positions in the mean ecliptic and equinox of date. House rotation uses UT and mean obliquity uses TT.
* All seven house systems use the Houses kernel. Both requested and effective system are visible. Placidus and Koch fall back to Porphyry at the polar circle. Exact poles and undefined horizon geometry are rejected. Day or night for the lots is determined by the apparent topocentric solar centre crossing the geometric horizon at sea level, without refraction.
* Zodiac supplies the degrees, text and planetary dignities. Minor bodies have no assigned traditional dignity. All seven pattern detectors consume the same aspect edges as the chart indexes. Summaries cover elements, modalities, quadrants, hemispheres, polarity, retrogrades, dignities and patterns. The package also retains its lighter UT snapshot API. Standalone numerical callers can use the owning modules without assembling a full chart.
* The birth validator reports the first invalid field. As in the underlying Time API, the caller supplies the civil offset. For local times during a daylight-saving overlap the choice of offset belongs to the caller.

## Accuracy

The [independent generator](test/natal/reference.py) uses pyswisseph 2.10.3.2 and Moshier at the same TT, with nutation disabled for ecliptic positions and houses. The four charts cover Ulm in 1879, London in 1926, J2000 and an Antarctic winter night. Every chart checks the ten major bodies, all twelve cusps, and solar day/night classification. These measurements supplement the wider module-specific Horizons, houses and aspect fixture grids.

| Maximum absolute difference from Swiss | Main JS | Rewrite JS | Native OCaml |
| --- | ---: | ---: | ---: |
| Longitude, arcseconds | 47.167 | 3.733 | 3.733 |
| Latitude, arcseconds | 0.536 | 0.536 | 0.536 |
| Longitude speed, arcseconds/day | 678.677 | 2.078 | 2.078 |
| House cusp, arcseconds | 3.405 | 0.426 | 0.426 |

Main’s longitude maximum comes from Pluto in 1879. After the [historical Pluto correction](EPHEMERIS.md#historical-pluto), the rewrite’s maximum comes from the Moon in London. The Swiss comparison includes the birth frame and time conversion; its cusp errors are separate from the [fixed-frame Placidus solver comparison](HOUSES.md#why-placidus-differs-from-the-swiss-grid). The 15-body and optional-point composition tests separately check the chart against the ephemeris and house APIs. They do not constitute independent Swiss accuracy measurements for the minor bodies.

## Performance and size

Median microseconds per complete default chart, arm64 macOS and native OCaml 5.4.1. The benchmark rotates a clean build of main at `c71bcc7e9572`, the public JS rewrite and a native executable. It varies 64 birth inputs, builds the full output on every call and checks sums from all three runs. Main and rewrite may have different aspect and pattern results.

| Run | Main JS | Rewrite JS | Native OCaml |
| --- | ---: | ---: | ---: |
| Node 20.20.2, 1950–2013 | 135.61 | 62.54 | 36.42 |
| Node 20.20.2, 1816–1879 | 136.95 | 63.46 | 36.40 |
| Node 24.14.1, 1950–2013 | 136.06 | 59.30 | 35.90 |
| Node 24.14.1, 1816–1879 | 134.48 | 56.15 | 36.35 |

The shipped ESM import of `calculateChart` bundled for a neutral platform measures **111,048 bytes minified / 61,538 gzip**, versus **85,073 / 33,312** on main. The import includes the unified all-body ephemeris and its fitted minor-body tables. The first implementation measured 77,652 bytes gzip. Writing the public JS indexes directly from the shared Aspects membership traversal kept the generic native hash-table implementation out of the bundle. This is purely a packaging and representation difference; edge membership and geometry remain shared.

Reproduce from the repository root with the opam environment active:

```sh
npm --prefix ocaml/js test
node ocaml/js/bench-natal.mjs
node ocaml/js/bench-natal.mjs --historical
node ocaml/js/size-natal.mjs
uv run --python 3.11 --with pyswisseph==2.10.3.2 python ocaml/test/natal/reference.py
```

## London lunar longitude investigation

At 01:40 UT on 21 April 1926 (JD 2424626.5697231255 TT), DE441 gives
132.126622072° geometric and 132.126437671° apparent geocentric longitude
in the mean ecliptic of date. The earlier kernel returned 132.127380331°.
The signed 3.394″ error comprises 2.730″ already in the truncated geometric
lunar theory and 0.664″ from using that longitude without lunar light time.
Swiss Moshier gives 132.126343379°, another 0.339″ below Horizons.

The working-tree correction extends Meeus longitude with amplitude-selected
ELP/MPP02 main-problem and planetary terms and applies first-order geocentric
angular light time. The secular planetary phases use their J2000 values and
rates. No natal chart or Horizons fixture was used to fit coefficients.
Latitude and range retain their existing conventions. The new longitude is
132.126249989°, or −0.676″ from Horizons and −0.336″ from Swiss.

| Mean-frame longitude error | Earlier rewrite max / RMS | Corrected max / RMS |
| --- | ---: | ---: |
| 31 daily epochs around London | 4.457″ / 2.322″ | 0.801″ / 0.398″ |
| 123 Horizons epochs, 1900–2100 | 7.583″ / 2.734″ | 1.258″ / 0.584″ |

Maximum errors across the four Swiss charts are 2.072″ longitude, 0.535″
latitude, 0.454″/day longitude speed and 0.426″ cusps for both targets.
The following medians in µs per default chart are from `js/bench-natal.mjs`
on Darwin arm64, main c71bcc7e9572, 64 input charts and 12 measured rounds.
Each row includes a fresh run of the same native binary.

| Years | Node | Main | Rewrite | Native |
| --- | --- | ---: | ---: | ---: |
| 1950–2013 | 20.20.2 | 135.65 | 67.76 | 39.85 |
| 1950–2013 | 24.14.1 | 136.10 | 62.81 | 38.75 |
| 1816–1879 | 20.20.2 | 131.24 | 67.63 | 38.64 |
| 1816–1879 | 24.14.1 | 134.37 | 61.10 | 39.09 |

The eclipse and compatibility failures described in the first London experiment
are resolved. See the [subsequent accuracy audit](ACCURACY.md) for updated
measurements, the wider chart grid, current bundle sizes and remaining limits.

## Transits at one TT instant

`chart.transitsAt(natalChart, tt, options?)` and native `Chart.transits_at ?bodies ?config natal tt` use the houses and target longitudes of an already calculated natal chart. In JavaScript a chart round-tripped through JSON works as well.

```ts
import { calculateChart, transitsAt } from 'celestine/chart';
import { asTT } from 'celestine/time';

const natal = calculateChart({
  year: 2000, month: 1, day: 1, hour: 12, minute: 0,
  timezone: 0, latitude: 48, longitude: 2,
});
const { moving, aspects } = transitsAt(natal, asTT(2459900), {
  bodies: ['Mars', 'Saturn'],
  aspects: { aspectTypes: ['conjunction', 'square', 'opposition'] },
});
```

- `moving` follows the requested order. Each entry contains the body, its full mean-of-date geocentric position and speed at TT, and its 1-based natal house. The default moving set matches main’s Sun and Mercury through Pluto. An explicit selection can include the Moon and any other Ephemeris catalogue body. An empty selection produces an empty snapshot. Duplicate moving bodies are rejected.
- Targets follow main’s chart-to-natal conversion: the planets and nodes present in the natal chart, plus `ASC` and `MC`. In each aspect, `body1` identifies the moving body and `body2` the fixed natal point. Their names can coincide. The fixed point has zero speed for phase determination. The snapshot shares its orb policy and strength calculations with `chart.transitAspects`.
- Use `events.findAspectTimes` for the TT of an exact contact with a fixed natal longitude, and `events.findAspectPasses` for intervals. At one instant, the two names and the aspect strength already support grouping or ranking the returned edges. Calendar grouping belongs to dated event results.

### Validation and cost

The four Swiss fixtures provide 16 birth/sky combinations. All 160 classical-body house assignments agree with the independent positions and cusp rings. Maximum differences in moving longitude, latitude and longitude speed were 2.072″, 0.447″ and 0.556″/day. Across 1,600 ordered planet pairs the snapshot selected exactly the 220 Swiss-derived major aspects, with a maximum separation difference of 2.896″. The tests also compare native and JavaScript for 576 placements and 972 aspect edges over 64 TT epochs. A retrograde Mars loop checks all three exact passes and the phase on either side. Cusp fixtures check both orientations at a cusp and at the adjacent representable longitude.

Median microseconds per snapshot on Darwin arm64. Each sample scans 64 TT dates repeatedly for one precomputed natal chart, with nine moving bodies. Main receives prebuilt natal targets and cusps and uses its public moving-body, aspect and house functions. Each lane evaluates each moving body once. Native timing excludes worker startup. The table records the final run; absolute times varied with host load.

| Runtime | Main JS | Rewrite JS | Release OCaml |
| --- | ---: | ---: | ---: |
| Node 20.20.2 | 63.55 | 29.80 | 13.73 |
| Node 24.14.1 | 77.91 | 36.40 | 17.54 |

The neutral browser import of `transitsAt` measures 162,086 minified bytes and 114,125 gzip bytes, including Ephemeris. Importing it alongside `calculateChart` measures 124,505 gzip bytes, an additional 882 bytes over `calculateChart` alone. Full Chart measures 125,465 gzip bytes. Reproduce with `ocaml/js/bench-transit-snapshot.mjs`, passing the release-built `ocaml/bench/transit_snapshot_bench.exe`, and `npm --prefix ocaml/js test`.
