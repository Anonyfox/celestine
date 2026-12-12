export function method(m) {
  if (!['Secondary', 'Minor', 'Tertiary', 'SolarArc'].includes(m))
    throw new RangeError('Unknown progression method');
  return m;
}
export function anglePolicy(policy) {
  if (policy === 'solar-arc') return 'solar_arc';
  if (policy === 'symbolic-time') return 'symbolic_time';
  throw new RangeError('Unknown angle method');
}
