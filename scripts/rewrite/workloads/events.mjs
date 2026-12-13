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
  search('findAspectTimes (Sun–Mars, 1 year)', (e, jd) => e.findAspectTimes('Sun', 'Mars', jd, jd + 365)),
  search('findAspectTimes (Moon–Saturn, 30 days)', (e, jd) => e.findAspectTimes('Moon', 'Saturn', jd, jd + 30)),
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
      'findStations, findSignIngresses, findLunarPhases, getMoonPhase, findSeasons, findAspectTimes, findVoidOfCourseMoon',
      'events/index.js',
      'events',
    ),
  },
];
