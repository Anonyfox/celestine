// The Horizons fixtures' frames converted into Celestine's, shared by the accuracy report
// (scripts/bench/accuracy.mjs) and the JS reference tests. Not a test file itself.

import { getHeliocentricPosition } from '../../../dist/index.js';
import { fw_gamma, fw_phi, fw_psi } from '../../../dist/lib/celestine/frames_data.js';

const wrap = (x) => ((((x + 180) % 360) + 360) % 360) - 180;
const arcsec = (a, b) => Math.abs(wrap(a - b)) * 3600;
// The Horizons fixtures' "mean ecliptic and equinox of date" is IAU 1976 precession (Lieske et
// al. 1977, A&A 58, 1, ζ_A, z_A, θ_A) with the IAU 1980 mean obliquity (Lieske 1979). Celestine's
// frame of date is the precession derived from its own model (≈ IAU 2006, its own equinox), about
// 0.3″/century apart. As in the OCaml exam (ocaml/test/support, to_our_frame), each fixture
// direction is rotated back to J2000 by the published IAU 1976/1980 angles and forward by the
// model's Fukushima–Williams angles, so residuals measure positions, not frame conventions.
const AS = Math.PI / 648000;
const D2R = Math.PI / 180;
const r1 = (a, [x, y, z]) => [
  x,
  Math.cos(a) * y + Math.sin(a) * z,
  -Math.sin(a) * y + Math.cos(a) * z,
];
const r2 = (a, [x, y, z]) => [
  Math.cos(a) * x - Math.sin(a) * z,
  y,
  Math.sin(a) * x + Math.cos(a) * z,
];
const r3 = (a, [x, y, z]) => [
  Math.cos(a) * x + Math.sin(a) * y,
  -Math.sin(a) * x + Math.cos(a) * y,
  z,
];
const horner = (c, t) => c.reduceRight((acc, a) => a + t * acc, 0);
const cartesian = (lon, lat) => [
  Math.cos(lat * D2R) * Math.cos(lon * D2R),
  Math.cos(lat * D2R) * Math.sin(lon * D2R),
  Math.sin(lat * D2R),
];
const spherical = ([x, y, z]) => [Math.atan2(y, x) / D2R, Math.atan2(z, Math.hypot(x, y)) / D2R];
// ICRF equatorial → Celestine's mean ecliptic and equinox of date: R3(−ψ̄) R1(φ̄) R3(γ̄).
const ours = (t, v) =>
  r3(-horner(fw_psi, t) * AS, r1(horner(fw_phi, t) * AS, r3(horner(fw_gamma, t) * AS, v)));
const ourInverse = (t, v) =>
  r3(-horner(fw_gamma, t) * AS, r1(-horner(fw_phi, t) * AS, r3(horner(fw_psi, t) * AS, v)));
/** A direction (lon, lat), degrees, of the IAU 1976/1980 mean ecliptic of TT `jd`, in ours. */
export function toOurFrame(jd, lon, lat) {
  const t = (jd - 2451545) / 36525;
  const zeta = (2306.2181 * t + 0.30188 * t * t + 0.017998 * t ** 3) * AS;
  const z = (2306.2181 * t + 1.09468 * t * t + 0.018203 * t ** 3) * AS;
  const theta = (2004.3109 * t - 0.42665 * t * t - 0.041833 * t ** 3) * AS;
  const eps = (84381.448 - 46.815 * t - 0.00059 * t * t + 0.001813 * t ** 3) * AS;
  const icrf = r3(zeta, r2(-theta, r3(z, r1(-eps, cartesian(lon, lat)))));
  const [l, b] = spherical(ours(t, icrf));
  return { longitude: l, latitude: b };
}
/** Our longitude minus Horizons' for an ecliptic point of their frame of date. */
export const frameOffset = (jd, lon, lat = 0) => wrap(toOurFrame(jd, lon, lat).longitude - lon);
// The frame used above must be the package's: J2000 → date for Earth through ours equals the
// public getHeliocentricPosition in the frame of date (both are M(T) = FW(T)·FW(0)ᵀ).
export let frameCheck = 0;
for (let jd = 2086310.5; jd < 2816790; jd += 36524.25 / 3) {
  const t = (jd - 2451545) / 36525;
  const j = getHeliocentricPosition('Earth', jd, { frame: 'j2000' });
  const d = getHeliocentricPosition('Earth', jd);
  const [l, b] = spherical(ours(t, ourInverse(0, cartesian(j.longitude, j.latitude))));
  frameCheck = Math.max(frameCheck, arcsec(l, d.longitude), arcsec(b, d.latitude));
}
if (!(frameCheck < 1e-6)) throw Error(`Frame constants disagree with the package: ${frameCheck}″`);
