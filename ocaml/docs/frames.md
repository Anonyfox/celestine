# Frames: precession, obliquity, nutation, sidereal time (module 4)

Spec: [formal/Spec/Frames.lean](../../formal/Spec/Frames.lean),
[formal/Spec/FastTrig.lean](../../formal/Spec/FastTrig.lean), and Earth's spin axis in
[formal/Spec/Dynamics.lean](../../formal/Spec/Dynamics.lean) (item 4). Derivation:
[ocaml/gen/frames_gen.ml](../gen/frames_gen.ml). Engine: [frames.ml](../lib/frames.ml). JS:
`celestine/time` (sidereal times, ERA, nutation, true obliquity) and `celestine/houses`
(`meanObliquity`, `obliquityOfEcliptic`).

## Physics (stage P)

Earth's spin axis is integrated in the oracle together with the whole system:
- the torque of the Moon and the Sun on the oblate Earth, k̇ = 3 μ H (k·r)(r × k)/(ω r⁵), with
  H = (C − A)/C, the dynamical ellipticity measured by VLBI (IERS 2010);
- geodetic precession, Ω × k with Ω = 3/2 μ☉ (r × v)/(c² r³).

The axis starts on the true pole at J2000 whose mean pole is the ICRF pole displaced by the IERS
frame bias (ξ₀, η₀). A short first pass measures the nutation offset needed for that. The ecliptic
is the mean orbital angular momentum direction of the Earth–Moon barycentre (IAU 2006 definition).
Precession, nutation and sidereal time are outputs; no IAU series is an input.

## Derivation (stage D, about 2 min at build time)

| Output | How |
|---|---|
| Mean ecliptic pole Ē(T) | polynomial part (degree 6, Legendre on T/10) of the EMB angular momentum direction |
| l, l′, F, D, Ω | polynomial parts (degree 4) of the oracle's osculating lunar and solar elements in the mean ecliptic and equinox of date |
| γ̄, φ̄, ψ̄, ε_A (Fukushima–Williams) | geometry of the GCRS pole, Ē and the true pole k; ψ, ε fitted as polynomial + periodic terms |
| Nutation Δψ, Δε | FFT lines of (true − mean) refined below one bin by golden section, identified as the nearest integer argument combination, fitted jointly with T-modulation |
| GMST − ERA | −(equation of the origins) − (equation of the equinoxes); the CIO locator s integrated along the oracle's true pole; polynomial part |

Fit residuals over 1000–3000: Δψ 0.016″, Δε 0.009″, GMST 0.004″. Of 54 identified nutation terms,
46 are kept: the truncation bound (`Spec.Frames.truncation_bound`, sum of the dropped amplitudes
at |T| = 10) is 2.9 mas in Δψ and 0.8 mas in Δε.

Mistakes caught on the way:
- Choosing the *simplest* combination within 1.5 FFT bins picked 2l′ for the semiannual line instead
  of 2L′ = 2(F − D + Ω). They differ by the perihelion's motion, a 1.2 rad phase drift over 2000
  years. Sub-bin refinement plus the nearest candidate fixed it: residual 0.84″ → 0.016″.
- The initial axis has to be placed so the *mean* pole of J2000 is the J2000 mean pole; otherwise
  the derived obliquity carries the ≈ 8″ nutation offset.

## Runtime (stage F)

- Mean obliquity, GMST − ERA and the five arguments: generated straight-line polynomials (Estrin)
  with literal coefficients in output units.
- ERA: only the JD's day fraction enters with factor one (`era_whole_days`); GMST = ERA + polynomial,
  fused into one value and one normalisation.
- Nutation: one fast sincos per fundamental argument (`Spec.Numerics.FastTrig`: Cody–Waite reduction,
  degree-11/12 Taylor polynomials, proven error < 2.2e-11, measured 6.9e-12), then a generated
  straight-line function forming every term by complex products. There are no other transcendental
  calls and no loops.

## Exam against ERFA (test-only references: obl06, pfw06, gmst06, era00, nut00b)

| Quantity vs ERFA | max ″ 1900–2100 | 1800–2200 | 1000–3000 |
|---|---:|---:|---:|
| mean obliquity ε_A | 0.0085 | 0.0107 | 0.0280 |
| ecliptic-of-date longitude (precession) | 0.1165 | 0.1601 | 0.8606 |
| ecliptic-of-date latitude (precession) | 0.0382 | 0.0463 | 0.0945 |
| nutation Δψ (vs IAU 2000B) | 0.1734 | 0.1782 | 0.1932 |
| nutation Δε (vs IAU 2000B) | 0.0597 | 0.0658 | 0.0778 |
| GMST (vs GMST06) | 0.0923 | 0.1308 | 0.7653 |

The differences are model differences, stated and not tuned:
- **Origin (≈ 80 mas at J2000 in γ̄ and in GMST):** the node of the J2000 ecliptic derived from the
  DE441 states lies 80 mas from IAU 2006's LLR-based value. Zodiac longitudes use our own equinox,
  so they are consistent with our own planets.
- **Precession rate (15 mas/cy in ψ̄, 12 mas/cy in γ̄):** rigid-Earth torque with the VLBI H, against
  IAU 2006's VLBI-fitted rate. It reaches 0.86″ at the span ends.
- **Nutation (≤ 0.19″):** rigid Earth without a fluid core. The 18.6-year amplitude is 17.2846″
  against 17.2064″. A non-rigid transfer function (free core nutation) is parked. It only affects
  the true-equinox option.

Derived against IAU 2006 for comparison: ψ̄ rate 5038.4670 against 5038.4815″/cy, obliquity rate
−46.8377 against −46.8368″/cy, GMST rate 4612.1547 against 4612.1565″/cy, and GMST(J2000) =
280.460644° against 280.460618° (IAU 1982).

## Speed (cold per call, Node 24)

| Workload | main ns | rewrite ns | ratio |
|---|---:|---:|---:|
| greenwichMeanSiderealTime | 19.3 | 2.0 | 0.10 |
| meanObliquity(T) | 6.0 | 5.5 | 0.92 |
| nutation (main: Δψ only, 13 terms; ours: Δψ and Δε, 46 terms) | 233 | 156 | 0.66 |
