# Time foundations — civil calendar arithmetic

The input uses astronomical year numbering. The historical conversion switches
from Julian October 4 to Gregorian October 15 in 1582. This first proof covers
legal calendar dates in each regime. The forward API also accepts elapsed hours
outside one civil day. The separate local-day and date-validation APIs use
proleptic Gregorian rules. The anchor at noon and the two reform dates agree
with the [US Naval Observatory convention](https://aa.usno.navy.mil/data/JulianDate).

## Derivation

Number the months from March = 0 to February = 11. For January and February,
subtract one from the civil year to get the March-based year Y. Leap day now
occurs at the end of the year. For month M and one-based day D, compute:

    monthStart(M) = floor((153M + 2)/5)
    julianYears(Y) = 365Y + floor(Y/4)
    gregorianYears(Y) = julianYears(Y) − floor(Y/100) + floor(Y/400)
    Julian noon JDN = julianYears(Y) + monthStart(M) + D + 1721117
    Gregorian noon JDN = gregorianYears(Y) + monthStart(M) + D + 1721119

The month prefix produces the eleven ordinary month lengths and starts February
on day 337 (zero-based). The year difference supplies the correct February
length, including negative years. JD zero and J2000 fix the two epoch constants.

Three identities explain the implementation. Multiplication by 365.25 and
floor count every fourth leap day. For twelve valid months, the integer part of
30.6001(M+4) equals monthStart(M)+122. If C = floor(Y/100), the Gregorian
correction 2−C+floor(C/4) equals 2+floor(−3C/4). The factor −0.75 is exactly
representable in binary64. These identities remove the 4716-year addition and
reduce the century correction to one division, a multiplication and two floors.
The signed sub-day contribution is added once after computing the integer noon.

## Guarantees and evidence

[Lean declarations](Celestine/Calendar.lean) check the year recurrence, the
Julian four-year and Gregorian 400-year cycles, the month lengths, epoch
anchors, reform continuity and the forward formula. The decoder uses a
March-based year, a month index and a remainder. The Gregorian century
correction is monotone across a year and repeats with a known offset every
146097 days. The proof checks the endpoints of one 400-year era and extends
them to arbitrary integer years. The composed theorem `round_trip` proves that
the rational decoder recovers the original year, month and day for every valid
date within its chosen calendar. The sub-day proofs establish the clock-unit
conversion, 24-hour rollover and signed-remainder decision at both half-day ties.

For signed 32-bit years, the adjusted year and its product with 365.25 fit in
binary64 exactly (even four times the product fits below 2⁵³). In the
Gregorian branch the maximum absolute rounding error in Y/100 is below
2⁻²⁸, comfortably inside the 0.01 gap between a noninteger hundredth and an
integer. Exact integer quotients remain exactly representable. The
`century_floor` theorem applies the binary64 error envelope to this division, and
`month_product` certifies the safe floor bins for all twelve adjusted months.
[Machine-arithmetic lemmas](Celestine/TimeArithmetic.lean).
These are mathematical proofs and an arithmetic error argument. Compiler
lowering and public API behavior are exercised by tests.

The executable oracle starts at a known noon and increments by one for every
legal date. On Node 20, Node 24 and native OCaml, 147926 noons were exact in
both directions. The set includes a complete Gregorian era, a Julian leap
cycle starting at JD zero, the reform and the first signed 32-bit year.
Existing tests also cover subsecond offsets near JD zero and the public
timezone and extended-hour conventions. The smallest Melange integer exposed
a genuine lowering error. January 1 at noon had returned +784370123490 from
JS when subtracting one year overflowed. Both targets now return −784366681374.

## Measurements

Apple M5, Node 20.20.2 and 24.14.1, native OCaml 5.4.1 release. Public forward
conversion with varying inputs. Node uses 16 rotated, calibrated batches.
Native numbers are medians of three runs of the existing native calendar
benchmark. Its input distribution and call boundary differ from the JS harness.

| Median ns per conversion | main JS | previous rewrite | current rewrite |
|---|---:|---:|---:|
| Node 20 | 10.81 | 9.51 | 9.34 |
| Node 24 | 11.65 | 9.47 | 9.34 |
| Native | — | 5.83 | 5.01 |

The JS difference from the previous rewrite is small enough to treat as
roughly level. The native median improved by 14%. Four other evaluations
were tried, including separate century divisions, reciprocal multiplications,
a shared quotient, and an integer shift. The shift performed well but narrowed
the century to a Melange integer, introducing a second overflow risk on large
numeric inputs. The retained form keeps the correction in binary64.

| Browser entry | main min / gzip | previous min / gzip | current min / gzip |
|---|---:|---:|---:|
| toJulianDate | 536 / 355 | 440 / 303 | 414 / 291 |
| Full Time | 5502 / 2571 | 14381 / 6337 | 14355 / 6329 |

The rewrite namespace also includes civil-day, TZif and explicit time-scale
operations. The single-function import gives the like-for-like size comparison.

Reproduce from the repository root with `(cd formal && lake build)`,
`npm --prefix ocaml/js run build`, and `node ocaml/js/size-time.mjs`.
After building main and preserving the previous preview distribution, run
`node ocaml/js/bench-time.mjs dist/time/index.js calendar /path/to/previous/time.js`
on each Node major. Use `dune exec --profile release ocaml/bench/time_bench.exe`
for native. The calendar regression is in `ocaml/js/parity.test.mjs`.

## Dependency order

The [UT ↔ TT audit](DeltaT.md) now gives the inverse bounds at every ΔT knot
and the measured discrepancy with Earth rotation observations. After Time, angle reduction and
frame transforms supply shared contracts for Zodiac, Ephemeris, Houses and
Aspects. Event and chart calculations can then reuse those contracts.
