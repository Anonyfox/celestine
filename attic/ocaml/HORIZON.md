# Rise, set, twilight and meridian passage

Events searches a half-open interval of terrestrial time (TT) at a geodetic observer. Each event carries its TT Julian date and the corresponding model-derived UT date. Time owns the conversion from a local calendar day, including daylight-saving changes.

```ts
import { localDayToUT, toTT } from 'celestine/time';
import { findAltitudeCrossings, findMeridianPassages } from 'celestine/events';

const site = { latitude: 69.65, longitude: 18.96 };
const day = localDayToUT({ year: 2026, month: 6, day: 21 }, 'Europe/Oslo');
const start = toTT(day.startJD), end = toTT(day.endJD);

const daylight = findAltitudeCrossings('Sun', site, start, end, 'sunrise');
const twilight = findAltitudeCrossings('Sun', site, start, end, 'civil');
const passages = findMeridianPassages('Moon', site, start, end);
```

On a polar day, `daylight.initial` can be `'above'` with an empty event list. A rise moves from below to above the threshold, a set moves from above to below, and a touch reaches the threshold at an extremum. The returned state refers to the start of the actual search interval. An empty interval returns that state and zero events.

| Horizon | Quantity used |
|---|---|
| A number from −90° through +90° (default 0°) | Geometric altitude of the physical body's centre above the local horizontal plane |
| `sunrise`, `moonrise` | Apparent upper-limb crossing of the respective body, using fixed horizontal refraction of 34 arcminutes and its distance-dependent angular semidiameter |
| `civil`, `nautical`, `astronomical` | Geometric solar-centre altitude of −6°, −12° or −18°, respectively |

All conventions include topocentric parallax and first-order diurnal aberration from the observer’s eastward rotational velocity. Semidiameters use radii of 695,700 km for the Sun and 1,737.4 km for the Moon. The WGS84 elevation in metres changes the observer's position. The local horizon is level. Mountain skylines, dip to a distant sea horizon and weather-dependent refraction would describe different observing conditions. The lunar nodes and apogees have no physical observing distance.

Ephemeris produces a true-of-date equatorial direction from the apparent position at TT and rotates the geodetic observer using UT. Its `observeBody` and `observerAtInstant` return west-positive topocentric hour angle in degrees. Events locates upper passage at hour angle 0° and lower passage at ±180°. This definition also works at the geographic poles, where the supplied longitude selects the reference meridian. A moving Moon can reach its altitude maximum at a different instant from upper passage. Chart and eclipse visibility retain their geometric centre conventions.

The native entry points are `Celestine.Events.altitude_crossings` and `Celestine.Events.meridian_passages`. For example:

```ocaml
let site : Celestine.Frames.observer =
  { latitude = 69.65; longitude = 18.96; elevation = 0. }
let daylight start_tt end_tt =
  Celestine.Events.altitude_crossings `Sun site start_tt end_tt `Sunrise
```
