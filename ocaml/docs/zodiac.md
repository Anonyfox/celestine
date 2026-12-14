# Zodiac (module 8)

Spec: [formal/Spec/Zodiac.lean](../../formal/Spec/Zodiac.lean). Engine: [zodiac.ml](../lib/zodiac.ml).
Binding: [zodiac.mjs](../js/src/zodiac.mjs). Root namespace `zodiac` (the package has one entry, `celestine`) (main's full surface:
`eclipticToZodiac`, `formatZodiacPosition`, sign info, dignities, enums, tables).

## Formulas

| Piece | Lean | Statement |
|---|---|---|
| Sign split | `signIndex`, `inSign`, `decompose` | `normDeg λ = 30·⌊normDeg λ/30⌋ + inSign`, sign ∈ 0…11, inSign ∈ [0, 30) |
| Runtime split | `inSign_of_rem`, `signIndex_add_turns` | any `30k + r` with `0 ≤ r < 30` is the split; whole turns change nothing |
| Degrees/minutes/seconds | `dms`, `roundHalfUp` | truncate degrees and minutes, seconds `⌊s + ½⌋` clamped to 59 (main's rule) |
| No carry ever | `dms_range` | degree ≤ 29, minute ≤ 59, second ≤ 59: the label never crosses the sign |
| Accuracy | `dms_error`, `dms_error_unclamped`, `dms_clamped_iff` | recomposed label within 1″ always, within ½″ unless the exact seconds are ≥ 59.5 |
| Sign properties | `element`, `modality`, `polarity`, `trine_element`, `square_modality`, `sextile_polarity`, `element_card`, `modality_card` | `s mod 4`, `s mod 3`, `s mod 2`; trines share the element, squares the modality |
| Dignities | `rulerships`, `exaltation`, `dignity`, `detriment_opposite`, `fall_opposite`, `domicile_detriment_disjoint`, `exaltation_fall_disjoint`, `precedence_overlap`, `rulers_per_sign` | main's precedence; the order matters only for Mercury in Virgo (domicile) and Pisces (detriment) |

Everything is over ℝ. The binary64 evaluation is checked exhaustively (below).

## Tricks

- Longitudes already in [0, 360) skip the remainder (`normDeg_unique`, k = 0); others take one exact
  `fmod` (`Numerics.normDeg_of_rem`). Main runs two remainders and an addition that rounds.
- Sign = `⌊l · fl(1/30)⌋`: the product is monotone in `l`, equals `k` at `l = 30k` and stays below
  `k + 1` at the largest double below `30(k + 1)`. The tests check those 24 points, which places every
  `l`. Then `l − 30k` is exact (Sterbenz), so it is the remainder `inSign_of_rem` asks for. No second
  `fmod`.
- Minutes, seconds and degrees label from two 60-entry string tables instead of `padStart`.

## Differences from main (main is wrong in each)

- Main normalises with `((λ % 360) + 360) % 360`. The addition rounds, so its `longitude` is off by
  up to 6e-14° even for inputs already in range (0.1 becomes 0.10000000000002274). Near a sign boundary
  this changes the sign: main puts 29.999999999999993° in Taurus. The rewrite is exact. In a
  2,000,000-point sweep, 10,735 labels differ, all where main's rounded longitude differs from the
  exact one. That is 8,536 of 400,000 points within 5e-13° of a boundary and 2,199 of 400,000 exact
  arcsecond grid values. Uniform random longitudes show no difference.
- The clamp is kept for parity. 10,031 of the 1,296,000 exact arcsecond labels (0.8 %) read
  `d°(m−1)'59"` instead of `d°m'00"`, because the binary64 value lies a fraction of an ulp below the
  grid. Both implementations do this, and it stays inside `dms_error`.
- An unknown planet name throws a `TypeError` with a message, as main's does by accident.

## Exam (native and JS)

- Native ([zodiac_test.ml](../test/zodiac/zodiac_test.ml)): all 12 boundaries and their predecessors;
  every arcsecond of every sign (1,296,000 labels) for ranges, `decompose` bit-exact, the ½″/1″
  recomposition bound and the label off by at most the clamp; 500,000 seeded longitudes in ±1e15
  (exact normalisation); main's test cases; all 120 planet/sign dignities against the Spec's rules.
- JS ([zodiac.test.mjs](../js/test/zodiac.test.mjs)): 2,000,000 seeded longitudes against main
  (differences attributed as above); `formatZodiacPosition` against main for 20,000 positions × 18
  option sets (the decimal form against `toFixed`); dignities, `SIGN_DATA`, enums and all tables
  `deepStrictEqual` to main, key order included.

## Measured (arm64 macOS, Node 24, 2026-12-12)

| Workload | main ns/call | rewrite ns/call | ratio |
|---|---:|---:|---:|
| eclipticToZodiac (0–360) | 42.3 | 6.8 | 0.159 |
| eclipticToZodiac (−720…1080) | 81.2 | 54.5 | 0.661 |
| formatZodiacPosition (mixed options) | 62.7 | 56.3 | 0.894 |
| getPlanetaryDignity | 27.3 | 18.2 | 0.666 |

`formatZodiacPosition` is cold formatting. Run alone it measures 0.56. Run after the other
workloads, garbage collection from their allocations narrows the margin.

| Import | main min / gzip | rewrite min / gzip | gzip ratio |
|---|---:|---:|---:|
| eclipticToZodiac | 1084 / 686 | 1245 / 614 | 0.895 |
| getPlanetaryDignity | 2163 / 1068 | 1458 / 833 | 0.780 |
| whole surface | 4420 / 2039 | 5042 / 2339 | 1.147 |
