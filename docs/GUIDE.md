# Module guide

Every example below is a complete program; run it with Node 20 or later after
`npm install celestine`. Everything is imported from the one entry, `celestine`, either
by name or through its namespaces (`time`, `ephemeris`, `zodiac`, `houses`, `aspects`,
`chart`, `events`, `transits`, `progressions`). The [README](../README.md) has the
measured accuracy, sizes and speed; the [API documentation](https://anonyfox.github.io/celestine)
has every signature.

## Conventions

- **Time scales.** `toJulianDate` turns a civil date into a **UT** Julian Date.
  Positions and searches take **TT** Julian Dates: convert with `toTT(jdUT)`, and back
  with `toUT(jdTT)`. Every event carries `jd` (TT) and `jdUT`. In 2026, TT − UT is
  about 69 seconds.
- **Frames.** Longitudes are apparent geocentric ecliptic longitudes in the mean
  ecliptic and equinox of date. `includeNutation: true` selects the true equinox of
  date wherever it is accepted.
- **Units.** Angles in degrees, distances in AU, rates in degrees per day. A negative
  `longitudeSpeed` means retrograde motion; `isRetrograde` is exactly
  `longitudeSpeed < 0`.
- **Supported dates.** Sun, Moon, planets and Pluto: 1000–3000 CE. Chiron, Ceres,
  Pallas, Juno and Vesta: 1800–2200 CE. Outside the span a position is `NaN` in every
  field, and a search window outside it throws a `RangeError`.
  `getSupportedRange(body)` returns `{ start, end }` as TT Julian Dates.
- **Errors.** A value of the wrong kind throws a `TypeError`; a value outside its
  domain throws a `RangeError`.

## Time

`toJulianDate` takes `{ year, month, day, hour, minute, second, timezone? }`;
`timezone` is hours east of UT (default 0). The calendar is Julian through 1582-10-04 and
Gregorian from 1582-10-15. Hours may exceed 24.

```ts
import { deltaTAt, fromJulianDate, toJulianDate, toTT, toUT } from 'celestine';

const jdUT = toJulianDate({ year: 2026, month: 3, day: 20, hour: 14, minute: 46, second: 0, timezone: 0 });
const jdTT = toTT(jdUT);
console.log(deltaTAt(jdUT)); // TT − UT in seconds
console.log(fromJulianDate(toUT(jdTT))); // back to the calendar (UT)
```

Sidereal time and obliquity:

```ts
import {
  greenwichApparentSiderealTime, greenwichMeanSiderealTime, localSiderealTime,
  meanObliquity, nutation, toJulianDate, toTT, trueObliquity,
} from 'celestine';

const jdUT = toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 });
const gmst = greenwichMeanSiderealTime(jdUT); // degrees
console.log(localSiderealTime(gmst, 13.405)); // east longitude
console.log(greenwichApparentSiderealTime(jdUT));
const jdTT = toTT(jdUT);
console.log(meanObliquity(jdTT), trueObliquity(jdTT), nutation(jdTT));
```

## Ephemeris

```ts
import { getAllPositions, getMercuryPosition, getPosition, getSunPosition, toJulianDate, toTT } from 'celestine';

const jd = toTT(toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 }));
console.log(getSunPosition(jd)); // { longitude, latitude, distance, longitudeSpeed, isRetrograde }
console.log(getMercuryPosition(jd, { includeNutation: true }));
console.log(getPosition('Chiron', jd).longitude);

const { Sun, Moon } = getAllPositions(jd, ['Sun', 'Moon']);
console.log(Sun.longitude, Moon.longitude);
```

`getAllPositions(jd, bodies?, options?)` returns a plain object keyed by body name, in
the order asked, and shares one Earth state and frame between the bodies. Without
`bodies` it returns `DEFAULT_BODIES`: Sun through Pluto, the mean nodes, mean Lilith,
Chiron and the four asteroids. `includeSpeed: false` skips the rate; `longitudeSpeed`
is then 0 and `isRetrograde` false.

Lunar points: the mean node and mean Lilith come from the Moon's mean arguments; the true
node and true Lilith are the node and apogee of the Moon's osculating geocentric orbit.
In body lists they are `NorthNode`, `SouthNode`, `Lilith` (mean) and `TrueNorthNode`,
`TrueSouthNode`, `TrueLilith`.

```ts
import { getMeanLilith, getMeanNode, getTrueLilith, getTrueNode } from 'celestine';

const jd = 2461041.5; // TT
console.log(getMeanNode(jd).northNode, getTrueNode(jd).northNode);
console.log(getMeanLilith(jd).longitude, getTrueLilith(jd).longitude);
```

For an observer on the Earth (WGS84 latitude, east longitude, optional elevation in
metres): topocentric right ascension, declination, altitude, azimuth (north through
east) and hour angle, the phase of a body and the separation of two bodies.

```ts
import { getAngularSeparation, getPhase, observe } from 'celestine';

const jd = 2461041.5; // TT
const berlin = { latitude: 52.52, longitude: 13.405 };
const moon = observe('Moon', jd, berlin);
console.log(moon.altitude, moon.azimuth);
console.log(getPhase('Venus', jd).illumination);
console.log(getAngularSeparation('Moon', 'Jupiter', jd, berlin));
```

Heliocentric positions and the model's mean orbital elements:

```ts
import { getHeliocentricPosition, getOrbitalElements, getSupportedRange } from 'celestine';

const jd = 2461041.5; // TT
console.log(getHeliocentricPosition('Earth', jd)); // mean ecliptic of date
console.log(getHeliocentricPosition('Mars', jd, { frame: 'j2000' }));
console.log(getOrbitalElements('Mars', jd).period); // days
console.log(getSupportedRange('Vesta'));
```

## Zodiac

```ts
import { eclipticToZodiac, formatZodiacPosition, getPlanetaryDignity, getSignInfo, Sign } from 'celestine';

const position = eclipticToZodiac(280.3728);
console.log(position.signName, position.degree, position.minute, position.second);
console.log(position.formatted); // 10°22'22" Capricorn
console.log(formatZodiacPosition(position, { useSymbol: true }));
console.log(getSignInfo(Sign.Leo).element);
console.log(getPlanetaryDignity('Mars', Sign.Capricorn).state); // Exaltation
```

Seconds round half up and are clamped to 59, so a formatted position never names the
next sign.

## Houses

For a complete chart use `calculateChart`. The house functions take a local sidereal
time, an obliquity and a latitude, all in degrees:

```ts
import {
  calculateAngles, greenwichMeanSiderealTime, localSiderealTime, meanObliquity,
  placidusHouses, toJulianDate, toTT, wholeSignHouses,
} from 'celestine';

const latitude = 51.5074;
const longitude = -0.1278;
const jdUT = toJulianDate({ year: 2000, month: 1, day: 1, hour: 12, minute: 0, second: 0 });
const lst = localSiderealTime(greenwichMeanSiderealTime(jdUT), longitude);
const obliquity = meanObliquity(toTT(jdUT));
const { ascendant, midheaven } = calculateAngles(lst, obliquity, latitude);
console.log(placidusHouses(ascendant, midheaven, latitude, obliquity).cusps);
console.log(wholeSignHouses(ascendant).cusps);
```

Placidus and Koch fall back to Porphyry where they are undefined
(|latitude| ≥ 90° − obliquity).

## Aspects

Aspect detection works on any named longitudes. With `longitudeSpeed` given,
`isApplying` follows from the sign of the rate at which the deviation from exact
changes. Orbs are astrological conventions, not precision bounds.

```ts
import { AspectType, detectGrandTrine, findAllAspects } from 'celestine';

const bodies = [
  { name: 'A', longitude: 0, longitudeSpeed: 1 },
  { name: 'B', longitude: 121, longitudeSpeed: 0.1 },
  { name: 'C', longitude: 240 },
];
const aspects = findAllAspects(bodies, { aspectTypes: [AspectType.Trine] });
console.log(aspects.map((a) => `${a.body1} ${a.type} ${a.body2} ${a.deviation.toFixed(2)}`));
console.log(detectGrandTrine(aspects).length); // 1
```

## Charts

`calculateChart(birth, options?)` takes civil time and a place. `timezone` is hours
east of UT or an IANA zone name; latitude is north and longitude east. The chart
applies ΔT for the bodies and uses UT for the Earth's rotation.

```ts
import { calculateChart } from 'celestine';

const chart = calculateChart(
  {
    year: 1990, month: 6, day: 15, hour: 14, minute: 30,
    timezone: 'America/New_York', latitude: 40.7128, longitude: -74.006,
  },
  { houseSystem: 'koch', points: ['TrueNorthNode', 'Lilith'] },
);
console.log(chart.angles.ascendant.formatted, chart.angles.midheaven.formatted);
for (const body of chart.planets) {
  console.log(body.name, body.formatted, `house ${body.house}`, body.isRetrograde ? 'R' : '');
}
console.log(chart.aspects.length, chart.patterns.map((p) => p.type), chart.warnings);
```

Options:

- `houseSystem`: `'placidus'` (default), `'koch'`, `'equal'`, `'whole-sign'`,
  `'porphyry'`, `'regiomontanus'`, `'campanus'`. Inside the polar circles Placidus
  and Koch become Porphyry and `warnings` says so.
- `bodies`, `points`: the lists to compute (defaults `DEFAULT_CHART_BODIES`, the
  15 bodies, and `DEFAULT_CHART_POINTS`: true nodes and mean Lilith). The points are
  in `chart.points`, never in `chart.planets`.
- `includeNutation`: the true equinox for bodies, sidereal time and obliquity.
- `deltaT`: TT − UT in seconds instead of the model's value, for example to match
  another program.
- `aspects`: `false`, or `{ types, orbs, includeOutOfSign, minimumStrength, patterns }`.
  Aspects include the ascendant and midheaven and leave out the south nodes.

`calculateChartAt(jd, place, options?)` computes the same chart for a TT Julian Date.

## Events

Searches take a TT window `[startJD, endJD]` and return events in time order.

```ts
import { findLunarPhases, findSeasons, findSignIngresses, findStations, toJulianDate, toTT } from 'celestine';

const start = toTT(toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 }));
const end = start + 365;
console.log(findLunarPhases(start, end, { phases: ['full-moon'] }).length);
console.log(findSeasons(start, end).map((s) => s.type));
console.log(findSignIngresses('Mercury', start, end).map((i) => `${i.signName}${i.retrograde ? ' R' : ''}`));
console.log(findStations('Mercury', start, end).map((s) => `${s.type} ${s.signName}`));
```

- `findSignIngresses(body, start, end)`: every crossing of a sign boundary, forward or
  retrograde, with the sign entered and the sign left.
- `findStations(body, start, end)`: `type` is `'retrograde'` or `'direct'`. Mercury
  through Pluto, Chiron and the four asteroids; other bodies throw.
- `findLunarPhases(start, end, { phases })`: `'new-moon'`, `'first-quarter'`,
  `'full-moon'`, `'last-quarter'`, each with `moonLongitude` and `sunLongitude`.
- `findSeasons(start, end)`: equinoxes and solstices, defined on the Sun's longitude in
  the true equinox of date.
- `findAspectTimes(body, target, start, end, { angles })`: exact aspects between two
  bodies or to a fixed longitude.
- `getMoonPhase(jd, observer?)`: elongation, phase angle, illumination, the nearest
  principal phase (`phase`) and one of eight 45° sectors (`phaseName`).

### Rise, set and culmination

```ts
import { findCulminations, findRiseSet, localDayBounds } from 'celestine';

const berlin = { latitude: 52.52, longitude: 13.405 };
const day = localDayBounds({ year: 2026, month: 6, day: 21 }, 'Europe/Berlin');
for (const event of findRiseSet('Sun', day.start, day.end, berlin)) {
  console.log(event.type, event.jdUT, event.azimuth);
}
console.log(findRiseSet('Sun', day.start, day.end, berlin, { horizon: 'civil' }).length);
console.log(findCulminations('Moon', day.start, day.end, berlin));
```

`horizon` is `'standard'` (upper limb at the horizon with 34′ refraction, the default),
`'civil'`, `'nautical'`, `'astronomical'` (the Sun's centre at −6°, −12°, −18°) or a
geometric altitude in degrees. Circumpolar stretches give no events.

### Local days

`localDayBounds(date, timeZone)` returns the half-open bounds of a calendar day in an
IANA zone, as TT (`start`, `end`, for the searches) and UT (`startUT`, `endUT`), with
the day's length in hours (23 or 25 across a daylight-saving change). It uses the
host's `Intl` time zone data; no zone database ships with the library.

```ts
import { findAscendantSigns, getSignsDuring, localDayBounds } from 'celestine';

const day = localDayBounds({ year: 2026, month: 3, day: 29 }, 'Europe/Berlin');
console.log(day.hours); // 23
const rising = findAscendantSigns(day.start, day.end, { latitude: 52.52, longitude: 13.405 });
console.log(rising.map((r) => r.signName));
const signs = getSignsDuring(day.start, day.end, { bodies: ['Moon', 'Mercury'] });
console.log(signs.map((s) => `${s.body}: ${s.startSignName} → ${s.endSignName}`));
```

`findAscendantSigns` covers the window with sign intervals and accepts
|latitude| < 66°.

### Void-of-course Moon

A void runs from the Moon's last exact Ptolemaic aspect in a sign to its next
ingress. The default partners are the traditional ones, Sun through Saturn; many apps
use the modern set, and the void can then start hours apart:

```ts
import { findVoidOfCourseMoon, toJulianDate, toTT } from 'celestine';

const start = toTT(toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 }));
const modern = findVoidOfCourseMoon(start, start + 30, {
  bodies: ['Sun', 'Mercury', 'Venus', 'Mars', 'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto'],
});
for (const v of modern) console.log(v.signName, v.start, v.end, v.lastAspect?.body);
```

### Eclipses

`findEclipses(start, end, { kinds })` returns solar and lunar eclipses with greatest
eclipse in the window, in the definitions of NASA's Five Millennium Canons: type,
magnitude, gamma, and the Sun's and Moon's longitudes and signs. `findNextEclipse(jd)`
and `findPreviousEclipse(jd)` search up to 1200 days ahead or back.

```ts
import { findEclipses, getLunarEclipseLocal, getSolarEclipseLocal } from 'celestine';

const eclipses = findEclipses(2461041.5, 2461406.5); // TT, 2026
const place = { latitude: 40.4168, longitude: -3.7038 }; // Madrid
for (const eclipse of eclipses) {
  if (eclipse.kind === 'solar') {
    const local = getSolarEclipseLocal(eclipse, place);
    console.log(eclipse.type, local.localType, local.visible, local.maximum.obscuration);
  } else {
    const local = getLunarEclipseLocal(eclipse, place);
    console.log(eclipse.type, local.visibleAtMaximum, local.durations);
  }
}
```

Local circumstances use the WGS84 ellipsoid and airless geometric altitudes (no
refraction, terrain or lunar limb profile). Solar contacts are `partialBegin`,
`centralBegin`, `centralEnd`, `partialEnd`; lunar contacts `P1`, `U1` … `U4`, `P4`.
Contacts that do not occur are `null`.

## Transits

Transits compare moving bodies with a natal chart (or any list of
`{ name, longitude, kind? }` points).

```ts
import {
  calculateChart, findHouseIngresses, findNextTransit, getTransits, searchTransits,
  toJulianDate, toTT,
} from 'celestine';

const natal = calculateChart({
  year: 1990, month: 4, day: 26, hour: 11, minute: 50,
  timezone: 2, latitude: 52.52, longitude: 13.405,
});
const start = toTT(toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 }));

for (const t of getTransits(natal, start)) {
  console.log(t.body, t.aspect, t.point, t.deviation.toFixed(2), t.phase);
}
const passes = searchTransits(natal, start, start + 365, {
  bodies: ['Jupiter', 'Saturn'],
  orb: 1.5,
});
for (const pass of passes) {
  console.log(pass.body, pass.aspect, pass.point, pass.enterJD, pass.leaveJD, pass.exact.length);
}
console.log(findHouseIngresses('Mars', natal, start, start + 365).map((i) => i.house));
const sun = natal.planets.find((body) => body.name === 'Sun');
if (sun) console.log(findNextTransit('Saturn', sun.longitude, 90, start));
```

- `getTransits(natal, jd, options)`: aspects in orb at one instant, with `phase`
  (`'applying'` or `'separating'`) from the sign of the deviation's rate.
- `searchTransits(natal, start, end, options)`: one entry per pass through the orb,
  with every exact hit (several when the body turns retrograde over the point) and
  `clipped` flags at the window's ends.
- Orbs: `transitOrb` is the default rule (base orb per aspect, +1 for a transiting Sun
  or Moon, +1 for a natal luminary, +1 for an angle, +0.5 for Jupiter through Pluto
  and Chiron). `orb` replaces it with one number or a function of the pair.
- `chartToNatalPoints(chart)` lists the points the transit functions use: the chart's
  planets and points (without the south nodes), the ascendant and the midheaven.

### Retrograde periods

```ts
import { findRetrogradePeriods, getRetrogradeProgress, toJulianDate, toTT } from 'celestine';

const start = toTT(toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 }));
const [period] = findRetrogradePeriods('Mercury', start, start + 120);
console.log(period.stationRetrograde.jdUT, period.stationDirect.jdUT, period.durationDays);
console.log(period.shadow.start.jdUT, period.shadow.end.jdUT);

const middle = (period.stationRetrograde.jd + period.stationDirect.jd) / 2;
const progress = getRetrogradeProgress('Mercury', middle);
console.log(progress?.phase, progress?.progress); // 'retrograde', about 0.5
```

The shadow runs from the last time the body stood at the direct station's longitude
before turning retrograde to its first return to the retrograde station's longitude.
`getRetrogradeProgress` returns `phase` (`'pre-shadow'`, `'retrograde'`,
`'post-shadow'` or `'outside'`) and `progress` in [0, 1], or `null` when no period is
near.

## Progressions

Progressions take a natal chart and a real date (TT).

```ts
import { calculateChart, calculateProgression, findProgressionEvents, toJulianDate, toTT } from 'celestine';

const natal = calculateChart({
  year: 1990, month: 6, day: 15, hour: 14, minute: 30,
  timezone: -4, latitude: 40.7128, longitude: -74.006,
});
const jd = toTT(toJulianDate({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0 }));
const secondary = calculateProgression(natal, jd);
console.log(secondary.age, secondary.solarArc, secondary.moon);
console.log(secondary.angles.ascendant.formatted);
const arc = calculateProgression(natal, jd, { type: 'solar-arc' });
console.log(arc.planets.map((body) => `${body.name} ${body.formatted}`));

for (const event of findProgressionEvents(natal, jd, jd + 3 * 365)) {
  console.log(event.kind, event.jdUT);
}
```

- `type`: `'secondary'` (default; a day per tropical year), `'tertiary'` (a day per
  tropical month), `'minor'` (a tropical month per tropical year) or `'solar-arc'`.
  `TROPICAL_YEAR` and `TROPICAL_MONTH` are the model's values in days.
- `angleMethod`: `'solar-arc'` (default; natal angles plus the solar arc in
  longitude), `'solar-arc-ra'` (in right ascension) or `'naibod'`.
- `findProgressionEvents` returns ingresses, stations, lunation phases and aspects to
  the natal chart in time order, each with the real date as `jd` and `jdUT`.

## Pitfalls

**UT versus TT.** `toJulianDate` returns UT; positions and searches take TT. Passing UT
where TT is expected evaluates positions about 69 seconds early (2026), which moves the
Moon by about 0.6′. `calculateChart` takes civil time and converts it itself.

**Mean versus true equinox.** The default is the mean equinox of date, the frame of
`calculateChart`. Swiss Ephemeris, astro.com and almanacs use the true equinox, which
differs by the nutation in longitude (up to about 17″). An event time shifts by that
angle divided by the body's speed: the Sun's 2026 cardinal ingresses from
`findSignIngresses` lie 2.5–3.9 minutes from `findSeasons` (which is defined on the
true equinox); with `{ includeNutation: true }` they agree. Near a station a slow
planet's times can shift by hours. Pick one frame for a project and take natal
longitudes from the same frame.

**Small bodies outside 1800–2200.** Chiron, Ceres, Pallas, Juno and Vesta return `NaN`
outside 1800–2200 CE. `calculateChart` leaves default small bodies out with a warning
there and throws for ones you request; searches throw.

**Station names.** `findStations` reports `'retrograde'` and `'direct'`. The
compatibility function `findStationPoints` (in `transits`) keeps 0.9.0's
`'station-retrograde'` and `'station-direct'`; prefer `findStations` in new code.

## Migrating from 0.9.0

The [CHANGELOG](../CHANGELOG.md) lists every breaking change with its replacement.
