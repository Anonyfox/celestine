// Event searches: whole windows per call (each call searches from scratch; nothing is reused
// between calls). 64 varying windows per workload: one search costs 0.1–5 ms.
import { pairs } from './_helpers.mjs';

// 1600–2400 CE in TT, inside every body's span (main's theories accept any date)
const start = (r) => 2305447.5 + r() * 292000;
const few = (rand, f) => Array.from({ length: 64 }, () => f(rand));
const search = (name, call) => ({
  name: `events.${name}`,
  inputs: (rand) => few(rand, start),
  main: (m) => (jd) => call(m.events, jd),
  rewrite: (d) => (jd) => call(d.events, jd),
});

export const workloads = [
  search('findStations (Mercury, 1 year)', (e, jd) => e.findStations('Mercury', jd, jd + 365)),
  search('findStations (Saturn, 2 years)', (e, jd) => e.findStations('Saturn', jd, jd + 730)),
  search('findSignIngresses (Moon, 30 days)', (e, jd) => e.findSignIngresses('Moon', jd, jd + 30)),
  search('findSignIngresses (Mars, 1 year)', (e, jd) => e.findSignIngresses('Mars', jd, jd + 365)),
  search('findLunarPhases (30 days)', (e, jd) => e.findLunarPhases(jd, jd + 30)),
  search('findSeasons (1 year)', (e, jd) => e.findSeasons(jd, jd + 365)),
  search('findAspectTimes (Sun–Mars, 1 year)', (e, jd) =>
    e.findAspectTimes('Sun', 'Mars', jd, jd + 365),
  ),
  search('findAspectTimes (Moon–Saturn, 30 days)', (e, jd) =>
    e.findAspectTimes('Moon', 'Saturn', jd, jd + 30),
  ),
  search('findVoidOfCourseMoon (7 days)', (e, jd) => e.findVoidOfCourseMoon(jd, jd + 7)),
  {
    name: 'events.getMoonPhase',
    inputs: (rand) => Array.from({ length: 1024 }, () => start(rand)),
    main: (m) => m.events.getMoonPhase,
    rewrite: (d) => d.events.getMoonPhase,
  },
];

export const sizes = [
  {
    name: 'events: shared surface',
    ...pairs(
      'findStations, findSignIngresses, findLunarPhases, getMoonPhase, findSeasons, findAspectTimes, findVoidOfCourseMoon, findEclipses, findNextEclipse, findPreviousEclipse, getSolarEclipseLocal, getLunarEclipseLocal, findAscendantSigns, getSignsDuring, findTransitPasses',
      'events/index.js',
      'events',
    ),
  },
];

// eclipses (phase C)
const eclipseWindow = (r) => 2433282.5 + r() * 36525; // 1950–2050
workloads.push(
  search('findEclipses (1 year)', (e, jd) => e.findEclipses(jd, jd + 365)),
  {
    name: 'events.getSolarEclipseLocal (2026-08-12, varying observers)',
    inputs: (rand) =>
      Array.from({ length: 64 }, () => ({
        latitude: 30 + rand() * 40,
        longitude: -30 + rand() * 40,
      })),
    main: (m) => (o) => m.events.getSolarEclipseLocal(2461265.241041667, o),
    rewrite: (d) => (o) => d.events.getSolarEclipseLocal(2461265.241041667, o),
  },
  {
    name: 'events.getLunarEclipseLocal (2026-03-03, varying observers)',
    inputs: (rand) =>
      Array.from({ length: 64 }, () => ({
        latitude: -60 + rand() * 120,
        longitude: -180 + rand() * 360,
      })),
    main: (m) => (o) => m.events.getLunarEclipseLocal(2461102.98, o),
    rewrite: (d) => (o) => d.events.getLunarEclipseLocal(2461102.98, o),
  },
);
void eclipseWindow;

// phase D
const berlin = { latitude: 52.52, longitude: 13.405 };
workloads.push(
  {
    name: 'events.findAscendantSigns (1 day)',
    inputs: (rand) => few(rand, start),
    main: (m) => (jd) => m.events.findAscendantSigns(jd, jd + 1, berlin.latitude, berlin.longitude),
    rewrite: (d) => (jd) => d.events.findAscendantSigns(jd, jd + 1, berlin),
  },
  search('getSignsDuring (1 day, Sun … Pluto)', (e, jd) => e.getSignsDuring(jd, jd + 1)),
  search('findTransitPasses (Saturn conjunction, 2 years)', (e, jd) =>
    e.findTransitPasses('Saturn', 0, 0, 2, jd, jd + 730),
  ),
  search('findTransitPasses (Moon square, 90 days)', (e, jd) =>
    e.findTransitPasses('Moon', 280, 90, 2, jd, jd + 90),
  ),
  {
    name: 'events.localDayToUT / localDayBounds (Europe/Berlin)',
    inputs: (rand) =>
      Array.from({ length: 256 }, () => ({
        year: 1950 + Math.floor(rand() * 100),
        month: 1 + Math.floor(rand() * 12),
        day: 1 + Math.floor(rand() * 28),
      })),
    main: (m) => (date) => m.events.localDayToUT(date, 'Europe/Berlin'),
    rewrite: (d) => (date) => d.events.localDayBounds(date, 'Europe/Berlin'),
  },
);
