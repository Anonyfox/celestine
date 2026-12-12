# Event search and transit timing

A natal transit is a crossing against a fixed chart longitude. The same search
against a second ephemeris body gives a moving aspect. Both live in
`celestine/events` and native `Celestine.Events`. For an observation at one
instant, `chart.transitAspects` compares the sky with natal positions.
The rewrite has no `transits` package subpath or root namespace.

```ts
import { asTT } from 'celestine/time';
import { findAspectTimes, findAspectPasses } from 'celestine/events';

const interval = { start: asTT(2460380), end: asTT(2460450) };
const natal = { moving: 'Mercury', target: { longitude: 24 }, aspect: 'conjunction' } as const;
const moving = { moving: 'Moon', target: 'Sun', aspect: 'square' } as const;

const exact = findAspectTimes(natal, interval); // direct, retrograde, direct
const passes = findAspectPasses([{ ...natal, orb: 1 }, { ...moving, orb: 2 }], interval);
```

Search intervals include the start and exclude the end. Exact events carry
`jd` in TT and `jdUT` in UT. Orb and shadow endpoints are TT. The default frame
is mean ecliptic/equinox of date. Set `includeNutation` for true equinox and
supply any fixed longitude in the intended frame. A fixed target stays at the
supplied number throughout the search. Angles and orbs are in degrees.
An unsigned angle matches both orientations. On an exact aspect, `target` is
the requested aspect angle and `retrograde` describes decreasing relative
longitude. Against a natal longitude this is the body's own motion.

Results are chronological. Each pass carries its input `queryIndex`. A
positive-orb pass is an interval with time spent in orb. Adjacent passes
join only when the body stays in orb between hits. A clipped window can
contain no exact hit. A zero orb returns point events. A body against itself
has no isolated aspect events. The older raw `findCrossings` uses inclusive
bounds.

`findRetrogradePeriods` reports complete retrograde/direct station pairs.
Either shadow endpoint can be absent if its direct crossing is outside the
search. Reported station epochs can be used as interval boundaries (station epochs
within 0.009 seconds of a boundary snap to it). `findHouseIngresses` accepts
a fixed house division and returns both house numbers using the same cusp
ownership as charts. For a single instant use `chart.getBodyHouse`.

## Search cost and limits

A batch samples each moving body once per scan step for all its fixed
targets, or samples both bodies together for each distinct ordered pair.
Sorted angle levels let a step consider only the crossings it can reach.
A sign change in relative speed splits the arc at its reversal. Each crossing
then uses bracketed Newton refinement with bisection fallback. Exact hits
are assigned to orb intervals in one chronological pass. The search splits
at ephemeris model boundaries rather than interpolating across a model change.

This is sampled numerical search. It assumes less than half a relative turn and
at most one reversal per step. Wider cadences are restricted to ordinary body
combinations in the modern interval. The tests include year-long comparisons
with independent six-hour brackets, two hits just below a Mercury reversal,
and both moving and fixed three-pass Horizons cases. They do not prove
completeness at arbitrary epochs or for degenerate tangencies.

## Accuracy

Worst absolute TT error against committed JPL Horizons reference instants, in
seconds. Ten fixed-target events are checked in both mean and true frames.

| Reference | Checks | Main JS | Rewrite JS | Native OCaml |
|---|---:|---:|---:|---:|
| Lunar phase | 64 | 14.531 | 3.060 | 3.060 |
| Two moving bodies | 38 | 369.214 | 54.619 | 54.619 |
| Fixed longitude | 20 | 28.777 | 28.776 | 28.776 |

All 122 rewrite Julian dates agreed exactly between native and generated JS
on the measured host. The largest time difference from Horizons was a
Jupiter–Saturn crossing. Across 20 independently timed pre/post shadow
crossings, the largest difference was 138.014 seconds and the largest
speed-scaled angular difference was 0.713 arcseconds. The existing per-body
limits are unchanged. Timings against Horizons include ephemeris error.

At the worst opposition, JD 2469824.2183450884 TT, the previous rewrite's
relative longitude missed by 1.031″. The relative rate was only 0.2535°/day,
so that angular error accounts for 98 seconds. Jupiter's new VSOP87D series
reduces the miss to 0.577″. Its generator selects terms by their maximum
contribution over 1800–2200, independently of event times. Analytic velocity
allows one state evaluation for light time and both speed samples.
On the separate 123-epoch Horizons Jupiter grid, maximum longitude and
latitude errors fell from 1.357″ and 0.636″ to 0.735″ and 0.170″.

## Performance

A Node CPU profile showed exception allocation inside Melange's array
heapsort. Sorting the input list before making the lookup array eliminates
that cost. Exact searches now visit only requested angles. Orb searches
share the midpoint of a segment across queries that have no boundary
there. Stations use bracketed Illinois false position.

In the modern interval Mercury against fixed targets and the Moon against
ordinary planets can take eight-day steps. An audit across all daily
alignments from 1800 through 2200 found a maximum eight-day lunar advance
of 129.07° across 1,460,900 windows. Every sampled daily relative advance
was positive. The 2,521 Mercury station brackets were at least 19 days apart.
Run `node ocaml/js/audit-event-strides.mjs` to reproduce this grid check.

Median milliseconds per 180-day call starting at JD 2460310.5 TT, on arm64.
The benchmark rotates main, both rewrite builds, and both native workers
through ten orders after calibration. Each row is a warm end-to-end search.

| Runtime and workload | Main JS | Previous JS | Current JS | Previous native | Current native |
|---|---:|---:|---:|---:|---:|
| Node 20, Mercury stations | 1.023 | 0.411 | 0.258 | 0.201 | 0.132 |
| Node 20, Moon–Sun squares | 4.796 | 2.269 | 1.068 | 1.280 | 0.714 |
| Node 20, 36 natal queries | 63.244 | 4.121 | 2.474 | 2.176 | 1.519 |
| Node 24, Mercury stations | 0.885 | 0.355 | 0.247 | 0.175 | 0.123 |
| Node 24, Moon–Sun squares | 3.430 | 1.439 | 0.771 | 0.942 | 0.514 |
| Node 24, 36 natal queries | 123.434 | 8.583 | 5.702 | 4.328 | 3.082 |

The calendar uses Mercury, Mars and Saturn against four natal longitudes,
three angles each, all with a two-degree orb. Main calls its per-query pass
API 36 times. The rewrite takes one batch, including clipped orb windows
without exact hits. The benchmark checks the total exact count on every lane.

## Browser import sizes

Neutral ESM consumer bundles, minified with esbuild and compressed with
fflate gzip level 9. These include the ephemeris and its coefficients.
The complete module inventories differ between main and the rewrite.

| Import | Main min / gzip bytes | Previous rewrite | Current rewrite |
|---|---:|---:|---:|
| All events | 81,555 / 34,636 | 182,311 / 111,866 | 175,132 / 110,820 |
| Stations | 58,521 / 25,260 | 153,939 / 101,456 | 147,570 / 100,594 |
| Exact aspects | 58,988 / 25,386 | 168,472 / 106,533 | 157,287 / 103,732 |
| Orb passes | 61,109 / 26,422 | 168,446 / 106,526 | 160,929 / 105,161 |

The six supplementary lunar coefficient tables now use the shared integer
decoder. Coefficients and summation order are unchanged. Moon and Jupiter
unpack their respective tables on first use. Neither adds a public import.

## Costs outside event search

For ten-body positions, the denser Jupiter series has a measurable cost.
Here are paired warm medians in microseconds on the 512-date ephemeris sweep.
Each timing includes all ten bodies.

| Workload | Main JS | Previous JS | Current JS | Previous native | Current native |
|---|---:|---:|---:|---:|---:|
| Node 20, positions | 77.78 | 56.71 | 62.31 | 40.83 | 40.15 |
| Node 20, with speeds | 121.43 | 74.04 | 71.68 | 51.00 | 47.99 |
| Node 24, positions | 64.67 | 45.94 | 49.45 | 34.20 | 35.01 |
| Node 24, with speeds | 102.59 | 60.00 | 61.70 | 40.49 | 41.39 |

Across 16 fresh processes per build, import plus first catalog position call
measured 11.031 → 10.847 ms on Node 20 and 9.458 → 9.398 ms on Node 24.
The first calculation alone rose from 5.975 to 6.018 ms and 5.117 to 5.310 ms,
respectively. These small cold-start differences are host-dependent. Reproduce
with `node ocaml/js/bench-barycentric-startup.mjs <previous-ephemeris.js>`.

A trial applying the Jupiter method to Uranus and Neptune also improved
some positions, but increased the worst shadow time error from 138 to 151
seconds and exceeded existing velocity limits. Those changes were discarded.

From the repository root, build with `npm --prefix ocaml/js run build`.
Run `npm --prefix ocaml/js test` for fixtures, native tests and consumer checks.
Run `node ocaml/js/audit-event-timing.mjs`, `npm --prefix ocaml/js run bench:events`
and `npm --prefix ocaml/js run size:events` to reproduce the comparisons.
For a five-lane event comparison pass the saved pre-change `events.js` and
`event_bench.exe` paths as positional arguments to `bench-event-timing.mjs`.

For progressed bodies, use [findProgressedAspectTimes](PROGRESSIONS.md). Its search interval and returned target dates are UT. Each hit also includes its symbolic TT epoch.

A longitude or exact aspect reached at a station counts once, with `retrograde: false`.
A sign or house ingress requires crossing the cusp. At a confirmed reversal, longitude
levels within 2 × 10⁻¹¹ degrees are numerically indistinguishable. The reported TT uses
the same station bracket when the search window is split.

## Retrograde progress

`getRetrogradeProgress(period, tt)` reuses a known period without evaluating
the ephemeris. The body overload searches around the supplied TT date, with an
optional search interval. An active station pair takes precedence over a
shadow. A missing shadow boundary can leave the phase unknown. Use a known
period when following the same retrograde across several dates.

The [progressed event API](PROGRESSIONS.md#timing-exact-events) shares the angular search.
[Benchmarks](PROGRESSED-EVENT-MEASUREMENTS.md) cover both retrograde overloads.

The fixed-longitude search uses whole-interval bounds for the Sun and lunar nodes and apogees. See the [longitude crossing proof, domain and measurements](../formal/README.md).
