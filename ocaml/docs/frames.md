# Frames: precession, obliquity, nutation, sidereal time (module 4)

Spec: [formal/Spec/Frames.lean](../../formal/Spec/Frames.lean),
[formal/Spec/FastTrig.lean](../../formal/Spec/FastTrig.lean), and Earth's spin axis in
[formal/Spec/Dynamics.lean](../../formal/Spec/Dynamics.lean) (item 4). Derivation:
[ocaml/gen/frames_gen.ml](../gen/frames_gen.ml). Engine: [frames.ml](../lib/frames.ml). JS:
the `time` namespace (sidereal times, ERA, nutation, mean and true obliquity).

## Physics (stage P)

Earth's spin axis is integrated in the oracle together with the whole system:
- the torque of the Moon and the Sun on the oblate Earth, k̇ = 3 μ H (k·r)(r × k)/(ω r⁵), with
  H = (C − A)/C, the dynamical ellipticity measured by VLBI (IERS 2010);
- geodetic precession, Ω × k with Ω = 3/2 μ☉ (r × v)/(c² r³).

This k is the angular momentum axis of a rigid Earth. The real Earth has a fluid core, a solid inner
core, an anelastic mantle and oceans; its figure axis (the CIP, what IAU 2000A describes) answers
each forcing frequency differently. That response is the transfer function of Mathews, Herring &
Buffett (2002, "MHB2000", the model behind IAU 2000A), applied per term in stage D below.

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
| Nutation Δψ, Δε | FFT lines of (true − mean) refined below one bin by golden section, identified as the nearest integer argument combination, fitted jointly with T-modulation; then each term made non-rigid (below) |
| GMST − ERA | −(equation of the origins) − (equation of the equinoxes); the CIO locator s integrated along the oracle's true pole; polynomial part |

Fit residuals over 1000–3000: Δψ 0.016″, Δε 0.009″, GMST 0.004″. Of 54 identified nutation terms,
47 are kept: the truncation bound (`Spec.Frames.truncation_bound`, sum of the dropped amplitudes
at |T| = 10) is 2.6 mas in Δψ and 0.8 mas in Δε.

Non-rigid Earth (`Spec.Frames.circular`, `figureFromMomentum`, `transfer`, `recombine_circular`).
Each fitted term is split into its prograde and retrograde circular motions of the pole
(X + iY = Δψ sin ε + i Δε), each at its own frequency ω in cycles per sidereal day in space
(from the argument rates and the Earth's spin rate), and multiplied by two factors:
1. rigid angular momentum axis → rigid figure axis: divide by 1 − (A/C) ω, with A/C = 1 − H. The
   figure axis moving at ωΩ needs the rotation axis tilted by ω times its offset (kinematics of a
   rigid body); the angular momentum axis is A/C of the way there. 6.9 mas in the fortnightly
   circular term, 17 mas in its Δψ.
2. rigid figure axis → real Earth: MHB eq. (42),
   T(σ) = (e_R − σ)/(e_R + 1) N₀ [1 + (1 + σ)(Q₀ + Σ_α Q_α/(σ − s_α))], σ = ω − 1, with the
   resonances (Chandler wobble, retrograde and prograde free core nutation, inner-core wobble) and
   coefficients of MHB Table 6 (`inputs/earth_rotation.ml`). The rigid Earth integrated here
   already has the real Earth's ellipticity (the VLBI H is MHB's estimate), so e_R = H/(1 − H) and
   N₀ = H_d/H_dR (MHB eq. 15) = 1 − 1.1e-8; MHB's tabulated N₀ = 1 + 1.224e-5 is the ratio to the
   rigid series REN-2000 and does not apply. At σ = −1 (precession) T = N₀ = 1
   (`Spec.Frames.transfer_zero_frequency`), so the derived precession is unchanged.

The complex factors give the out-of-phase terms of IAU 2000A from anelasticity, ocean tides and
core–mantle coupling: 18.6 years Δψ 17.2846″ → 17.2069″ (IAU 2000A 17.2064″), with 3.4 mas
out of phase (3.3 mas); Δε 9.2290″ → 9.2051″ (9.2052″). Semiannual −1.2713″ → −1.3185″
(−1.3171″); fortnightly −0.2041″ → −0.2276″ (−0.2276″).

Left out, all below 0.2 mas in any term: MHB Table 7's corrections to eq. (42) (≤ 0.11 mas, the
retrograde annual), the nonlinear terms (≤ 0.034 mas) and the geodesic nutation correction
(0.03 mas); the quadrature part of the T-modulated amplitudes (0.03 µas at |T| = 10). The free core
nutation itself is a free mode, not part of IAU 2000A, and not modelled.

Mistakes caught on the way:
- Choosing the *simplest* combination within 1.5 FFT bins picked 2l′ for the semiannual line instead
  of 2L′ = 2(F − D + Ω). They differ by the perihelion's motion, a 1.2 rad phase drift over 2000
  years. Sub-bin refinement plus the nearest candidate fixed it: residual 0.84″ → 0.016″.
- The initial axis has to be placed so the *mean* pole of J2000 is the J2000 mean pole; otherwise
  the derived obliquity carries the ≈ 8″ nutation offset.

## Mean arguments: what "mean" can mean (measured 2026-12-19)

The mean node and mean Lilith are the secular parts of Ω and λ̄☾ − l above. Against ERFA faom03
(Simon et al. 1994) the mean node differs by at most 0.286″ over 1900–2100 in our frame (offset
0.19″ at J2000, drift −0.09″/century); measured in faom03's own frame it is 0.678″, of which the
drift −0.40″/century is mostly faom03's IAU 1976 precession constant (0.30″/century). Main's
0.19″ came from using Simon's formula itself, which this rewrite takes only as a check.

A theory-style definition was tried and not adopted: λ̄☾ as the polynomial part of the true
longitude, l and F as the arguments that make the 22639″ sin l (longitude) and 18461″ sin F
(latitude) terms pure sines, l′ from the Sun's equation of centre, each fitted jointly with about
100 even-F (longitude) or odd-F (latitude) combinations of l, l′, F, D, Ω and the long-period
planetary lines found in the residual (Hansen's 271-year Venus term, 13.5″, among them). It
reproduces ELP's lead amplitudes (22639.58″, 18461.24″) and is stable across fit spans (Ω
constant 450161.145″ over ±1000 years, 450161.195″ over ±500), where the bare polynomial fit is
not (1.7″ and 0.45″/century across spans). But its node is 0.75″ above Simon's constant and
0.82″ above ELP/MPP02's (DE405 fit), and its mean perigee 0.86″ below Simon's, while the oracle's
true Moon and Sun at J2000 agree with DE440 to 0.01″ and our ecliptic is tilted only 0.03″
against IAU 2006 (a tilt moves the node periodically, not its mean). The difference is the
definition: theories carry small terms separately (tidal lag, for instance), and a 0.04″ cosine
term at the frequency of F moves the node by 0.8″. Below an arcsecond the mean node is a
convention, and Simon and ELP/MPP02 differ by 0.07–0.11″ among themselves. The arguments stay
the bare polynomial fit, the node is held to its measured 0.29″, and the generator of the
alternative is not kept. D and l′ come out 6–9″ from Simon's under every definition tried; they
only label the phases of the nutation and lunar series, so accuracy is unaffected.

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
| nutation Δψ (vs IAU 2000B) | 0.0111 | 0.0122 | 0.0761 |
| nutation Δε (vs IAU 2000B) | 0.0062 | 0.0069 | 0.0390 |
| GMST (vs GMST06) | 0.0923 | 0.1308 | 0.7653 |

The differences are model differences, stated and not tuned:
- **Origin (≈ 80 mas at J2000 in γ̄ and in GMST):** the node of the J2000 ecliptic derived from the
  DE441 states lies 80 mas from IAU 2006's LLR-based value. Zodiac longitudes use our own equinox,
  so they are consistent with our own planets.
- **Precession rate (15 mas/cy in ψ̄, 12 mas/cy in γ̄):** rigid-Earth torque with the VLBI H, against
  IAU 2006's VLBI-fitted rate. It reaches 0.86″ at the span ends.
- **Nutation (0.009″ vs IAU 2000A, 1800–2200):** Δψ against ERFA nut00a (the 401 yearly epochs
  of `ocaml/test/fixtures/nutation/nutation-iau2000a.json`) max 0.0094″, was 0.134″ for the rigid
  Earth; main met 0.05″. Against IAU 2000B (every 36.5 days) Δψ 0.012″ and Δε 0.007″ over
  1800–2200. The larger 1000–3000 values are not separated here: IAU 2000B's truncation (no
  planetary terms, built for 1995–2050) and the difference between the oracle's and IAU's argument
  polynomials and T-rates both grow towards the span ends. It only affects the true-equinox option.

Derived against IAU 2006 for comparison: ψ̄ rate 5038.4670 against 5038.4815″/cy, obliquity rate
−46.8377 against −46.8368″/cy, GMST rate 4612.1547 against 4612.1565″/cy, and GMST(J2000) =
280.460644° against 280.460618° (IAU 1982).

## Speed (cold per call, Node 24)

| Workload | main ns | rewrite ns | ratio |
|---|---:|---:|---:|
| greenwichMeanSiderealTime | 19.3 | 2.0 | 0.10 |
| meanObliquity(jd) (main: obliquityOfEcliptic) | 6.0 | 5.5 | 0.92 |
| nutation (main: Δψ only, 13 terms; ours: Δψ and Δε, 47 terms; measured in a busier `rewrite:check` run than the rows above) | 577 | 349 | 0.68 |
