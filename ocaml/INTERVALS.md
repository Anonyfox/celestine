# Event intervals and civil days

Events takes TT. Time resolves a civil date to a half-open UT interval. Conversion
is explicit, including on days with 23 or 25 hours.

```ts
import { localDayToUT, toTT } from 'celestine/time';
import { findAscendantSigns, findVoidOfCourseMoon, getSignsDuring } from 'celestine/events';

const day = localDayToUT({year: 2026, month: 3, day: 29}, 'Europe/Berlin');
const start = toTT(day.startJD), end = toTT(day.endJD);
const rising = findAscendantSigns(start, end, 52.52, 13.405);
const signs = getSignsDuring(start, end, {bodies: ['Mercury', 'Moon']});
const voids = findVoidOfCourseMoon(start, end);
```

- **Body signs.** The default is Sun through Pluto. Each report gives the instantaneous endpoint signs, all ingress crossings (including the end), and contiguous sign spans. A repeated sign on a retrograde return is retained. The next span owns a shared boundary. A point query has one span of zero length. Sign numbers are 0–11. Sign names and UT conversions remain available in Zodiac and Time.
- **Rising signs.** Longitude is east-positive. The search solves for the sidereal angle at which each ecliptic cusp rises, using Houses geometry, UT Earth rotation and TT obliquity. It works just inside the polar circle, including beyond main's fixed 66° cutoff. It rejects geometries where absolute latitude plus mean obliquity reaches 90°. No continuous sweep of twelve signs is promised there. Both sign queries default to mean equinox. Supply `includeNutation: true` for true equinox.
- **Void-of-course Moon.** A period begins at the final exact conjunction, sextile, square, trine or opposition in a lunar sign stay. By default the partners are Sun, Mercury, Venus, Mars, Jupiter and Saturn. With no qualifying aspect the entire stay is void. Periods overlapping either endpoint are returned complete, including the last aspect when present. Partner duplicates and the Moon itself are ignored. Nutation affects sign boundaries. A common rotation cancels from the angular separation.
- **Civil days.** Time uses the proleptic Gregorian calendar for this API, with astronomical years −271820 through 275759. Offsets in the result are minutes east of UTC, including historical fractions of a minute. A missing midnight advances to the first existing instant. A repeated midnight uses its first occurrence. An entirely skipped date raises an exception. UT follows the library's civil-time convention.

## Using identical time-zone rules

A JS zone name uses the host's ICU data. That version matters. For example, the
Mac's 2026f rules and the fixture's 2026c rules give different answers for
Havana on 2026-11-01. Supply the same zone file for reproducible browser,
server and native results. The library never loads it or changes the process
time zone. No zone database ships in the npm package.

```ts
import { localDayToUT, zoneFromTZif } from 'celestine/time';
const berlin = zoneFromTZif(zoneBytes); // Uint8Array supplied by the caller
const day = localDayToUT({year: 2026, month: 3, day: 29}, berlin);
```

```ocaml
(* Link celestine and celestine.zoneinfo. The input is the file's bytes. *)
let berlin = Celestine_zoneinfo.of_tzif zone_bytes in
Celestine.Time.local_day_to_ut ~offset_at:berlin ~year:2026 ~month:3 ~day:29
```

The same OCaml parser handles explicit transitions and recurring footer rules
on both targets. It reads a supplied byte buffer during decoding and owns the
resulting transitions. Changing the buffer later cannot change the offsets. It takes POSIX-time TZif data. Leap-second files and unspecified
offsets are rejected. The underlying civil-day calculation also accepts a pure
offset function in Unix seconds, with a whole-second offset east of UTC and at
most one transition per 48 hours.

## Verification

- All 60 Ascendant boundaries in five independent ERFA fixtures appeared in order. The maximum difference from the reference was 0.0000403 s on the rewrite and 0.0000805 s on main. These are fixture and numerical comparisons, not a physical timing guarantee for any observer.
- A separate 90-day ten-minute grid found the same 39 void periods with the same final bodies and angles. The maximum start difference was 0.01465 s. The grid uses the same ephemeris and an independent search. Native and generated JS are compared on the same intervals.
- The civil-day regression uses the original IANA fixtures, including half-hour daylight saving, skipped and repeated midnights, Apia's skipped date, and Monrovia's second-level offset. The independent Python audit made 4,946,150 offset comparisons on 341 compiled zones from IANA 2026c, sampling 1880–2150 and both sides of transitions. The shortest spacing between explicit transitions in those files was 597,600 seconds.
- Across 10,920 ephemeris positions the shared-code refactoring changed no tested longitude, latitude, speed, distance or retrograde flag relative to the preceding rewrite.

## Algorithm and measurement

The first lunar implementation collected every qualifying crossing for each
partner. The optimized path orders candidates by approximate time since their
last aspect, then decides whether each can improve the answer by evaluating
actual longitudes. It shares the Moon and observer computations at each
candidate boundary. The estimate never discards a candidate. The optimization
applies on the measured modern span to major planets whose relative longitude
with the Moon is monotone. Other targets and epochs use the general crossing
search. Only overlapping sign stays need partner evaluations.

Run from the repository root:

```sh
npm --prefix ocaml/js run build
dune build -p celestine @install @runtest
dune build ocaml/test/interval_reader.exe
node --test ocaml/js/intervals.test.mjs
python3 ocaml/gen/zoneinfo/audit.py
node ocaml/js/audit-intervals.mjs
node ocaml/js/bench-event-timing.mjs --intervals
```

The default Python audit uses the test zones in the repository. Pass a compiled
zoneinfo directory to audit a larger database. The test zones can be rebuilt with
`python3 ocaml/gen/zoneinfo/test-zones.py tzdata2026c.tar.gz`; the generator checks
the archive hash. The parser follows [TZif](https://www.rfc-editor.org/rfc/rfc9636.html).

### Timings

Local arm64 medians in **ms per query**. Each JS cell gives main / rewrite.
Native is the same workload from the Node 24 run. Main was built from Git
object `c71bcc7e9572`. Six interleaved rounds used calibrated batches. The
checksums match event counts or elapsed hours. Main also returns display names
and redundant timestamps on some queries, while the rewrite body-sign report
additionally returns the occupied intervals.

| Workload | Node 20.20.2 | Node 24.14.1 | Native OCaml |
| --- | ---: | ---: | ---: |
| Berlin civil day, named zone | 0.6271 / 0.00768 | 0.4892 / 0.00652 | 0.00041 |
| Ascendant signs, one day | 0.1066 / 0.00319 | 0.07585 / 0.00301 | 0.00257 |
| Ten bodies' signs, 30 days | 1.682 / 1.185 | 1.639 / 0.837 | 0.535 |
| Void Moon, 30 days, 13 periods | 6.799 / 1.763 | 6.552 / 1.920 | 1.249 |
| Void Moon, 365 days, 160 periods | 79.789 / 20.550 | 75.685 / 21.005 | 14.545 |

The native civil-day row uses decoded TZif. With the same predecoded zone,
the rewrite's JS civil-day times were 0.00140 ms on Node 20 and 0.00128 ms
on Node 24. Decode and cold ICU initialization are outside these hot timings.
The older ten-body ephemeris workload with speeds measured 38.377 / 37.843 µs
on Node 20 and 37.620 / 37.579 µs on Node 24 (previous / current rewrite).

### Browser size at the original interval port

Neutral-platform esbuild consumer, minified, gzip level 9. The old rewrite
already included the full ephemeris in Events. No time-zone files are in the
measured bundle.

| Import | Main gzip bytes | Previous rewrite gzip bytes | Current rewrite gzip bytes |
| --- | ---: | ---: | ---: |
| Events, all | 34,636 | 110,337 | 113,414 |
| Time, all | 2,571 | 3,732 | 6,960 |
| Ascendant signs | 2,942 | — | 3,994 |
| Body sign report | 25,976 | — | 103,638 |
| Void-of-course Moon | 26,205 | — | 104,778 |
| Civil-day conversion | 690 | — | 1,206 |
| TZif decoder | — | — | 3,135 |

**Both namespace checks failed at the time of this measurement.** Full Events was 179,623 minified and
113,414 gzip bytes against existing ceilings of 172,095 and 110,337. Full Time
was 17,506 and 6,960 against 8,536 and 3,742. Standalone ephemeris passed its
existing budgets, including the complete import at 102,211 gzip bytes. No
ceiling was increased.

### Follow-up on TZif decoding

The decoder now reads the original bytes directly and resolves each transition's
offset once. Against the preceding rewrite, decoding Europe/Berlin and querying
one instant took **20.86 → 2.96 µs on Node 20.20.2** and **21.91 → 2.08 µs on
Node 24.14.1**. Reusing the decoder cost 0.40 and 0.38 µs per lookup respectively.
Run `node ocaml/js/bench-zoneinfo.mjs /path/to/previous/dist` for the same
interleaved comparison. The TZif-only browser import fell from 3,135 to about
2,680 gzip bytes. Full Events now also fits its original cap at 170,129 minified /
109,720 gzip bytes.

The current Time bundle check caps the original exports at 7,873 minified /
3,694 gzip bytes. Separate caps cover the full namespace (14,410 / 6,357),
`zoneFromTZif` (6,217 / 2,620) and `localDayToUT` (2,220 / 1,190). Each
measurement bundles a neutral-platform ESM consumer.
