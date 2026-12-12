// Fresh process with only the published event import in the timed path.
const [entry, body, horizon] = process.argv.slice(2);
const start = 2460310.5, site = { latitude: 51.4779, longitude: -0.0015, elevation: 46 };
const began = performance.now();
const api = await import(entry);
const imported = performance.now();
const events = horizon === 'meridian' ? api.findMeridianPassages(body, site, start, start + 1)
  : api.findAltitudeCrossings(body, site, start, start + 1, horizon).events;
const done = performance.now();
console.log(imported - began, done - imported, done - began,
  events.length, events.reduce((s, e) => s + (e.jd - start), 0));
