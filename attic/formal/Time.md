# Time proof coverage

## Sidereal rotation

The IAU 1982 kernel takes UT1 as a Julian date. The exact seconds polynomial can be evaluated in turns by Horner's rule, removing whole solar days before adding the fractional day. This keeps the small rotation term on a useful floating-point scale. `sidereal_turns` and `drift_model` prove the identity. `gmst_error` bounds the complete circular error by **0.0000036 arcseconds** on JD 2305447 through 2634167, relative to the exact polynomial. This bound allows the rounded and exact answers to fall on opposite sides of the meridian.

The arithmetic hypotheses are the documented finite round-to-nearest error per operation, the coefficient graph, and the same input JD. Subtracting the integer floor of a positive JD in this range is exact. An exact intermediate product followed by one rounded sum also satisfies the graph's rounding assumptions. This is an arithmetic bound for the specified model. An observer's UT1 measurement has its own uncertainty.

The generated package and native reader reproduced the meridian in 208 ERFA fixture rows within **0.0000000287 arcseconds**. A separate BigInt oracle evaluates the polynomial in integer ticks over one common denominator. On 2,051 dates the maximum circular difference was **0.000000138 arcseconds**, including final conversion of the rational reference to binary64. [Theorems](Celestine/TimeArithmetic.lean) · [Executable comparisons](../ocaml/js/sidereal.test.mjs)

## Civil dates at a zone transition

A local date begins at the earliest UTC second whose local clock has reached its nominal midnight. For one transition at second C, let A be midnight minus the earlier offset and B be midnight minus the later offset. If A precedes C the answer is A. Otherwise the answer is max(C, B). This definition covers folds, gaps and changes exactly at midnight. A jump past an entire requested date is detected by comparing the resolved local clock with the following midnight.

The OCaml resolver only observes offsets. In the gap branch B < C ≤ A, so the two trial instants themselves bracket C. Searching that interval cuts the worst-case bisection depth for a one-hour jump from 18 queries on a two-day bracket to 12 on a one-hour bracket. The callback must supply integral offsets within one day, with at most one transition in each two-day window around nominal midnight. `midnight_boundary`, `resolve_boundary` and `firstChange_eq` prove earliest ownership and termination. `second_grid` bounds midpoint sums throughout the accepted civil year range. Tests cover 450 constructed offset and boundary combinations, pinned historical zone files, and TZif tables with zero through 65 transitions. A further 800 Berlin transitions exercise both sides of each rule change over a complete future Gregorian era. [OCaml kernel](../ocaml/lib/time.ml) · [Zone tests](../ocaml/js/intervals.test.mjs)

| São Paulo, 2018-11-04, µs per local date | Main JS | Previous rewrite | Current rewrite |
|---|---:|---:|---:|
| Node 20.20.2 | 828.917 | 37.325 | 29.021 |
| Node 24.14.1 | 670.792 | 31.580 | 24.882 |

| Varying one-hour gap, ns per local date | Previous rewrite | Current rewrite |
|---|---:|---:|
| Node 20.20.2 | 214 | 171 |
| Node 24.14.1 | 91 | 65 |
| Native OCaml | 140.67 | 122.01 |

The named-zone workload includes ICU. The synthetic workload exercises just the resolver with the transition at 1,024 varying positions. Main accepts named zones only. The full browser Time entry measured 14,033 minified bytes in both builds and 6,265 → 6,266 gzip bytes. An experimental single-turn angle fast path accelerated nearby angles but regressed distant ones on both Node majors and native. The general reducer remains in production.

Reproduce with `lake build` inside `formal`, `npm --prefix ocaml/js run build`, and `node ocaml/js/bench-midnight.mjs /path/to/previous/dist/time.js`. For native, build `ocaml/bench/time_bench.exe` on both revisions with the same benchmark driver and run each executable with `midnightGap`. Browser sizes use `node ocaml/js/size-time.mjs`.

## Fractional calendar and diagnostics

For finite binary64 inputs and round-to-nearest operations, fractional JD decoding contributes less than **11 picoseconds** relative to the supplied JD. Calendar encoding with |hour| ≤ 84, |zone| ≤ 14 and |minute|, |second| ≤ 60 contributes at most **1 nanosecond plus half the final JD spacing**. At J2000 this totals about **20.118 microseconds**. Larger finite hours have a magnitude-dependent bound. These figures describe representation error. The uncertainty of the input time is separate. The native and Melange builds are exercised against an integer oracle whose unit is the least binary64 subnormal, across 17,274 probes. [Proofs](Celestine/TimeEncoding.lean) · [Executable checks](../ocaml/js/parity.test.mjs)

Native six-place display previously rounded 0.0078125 to 0.007812. Both targets now print 0.007813. The native formatter adjusts the final digit only when nearest-even selects the lower of two equally near decimal integers. Lean proves the tie criterion, the corrected integer, decimal grid selection and the order in which validation emits messages. Native tests compare complete strings against ECMAScript, including negative zero, nonfinite values and the switch to exponential notation. [Proofs](Celestine/TimeDiagnostics.lean) · [ECMAScript toFixed](https://tc39.es/ecma262/multipage/numbers-and-dates.html#sec-number.prototype.tofixed)

## TZif transition ownership

The decoder preserves ordering on the original signed 64-bit words. Its search keys round up to the first representable query instant that owns a transition. This handles distinct transitions closer together than one binary64 step. A modern file's footer governs its final transition and later instants. Recurring rules can cross New Year in either direction. Rules in separated interior months can use the current year alone. Other rules compare the most recent start and end across year boundaries. [TZif specification](https://www.rfc-editor.org/rfc/rfc9636.html#section-3.2) · [Proofs](Celestine/Zoneinfo.lean) · [Both-target fixtures](../ocaml/js/intervals.test.mjs)

Berlin zone file, median microseconds per operation. Decoding includes one lookup. The standalone lookup uses a decoded zone for January 2025.

| Runtime | Previous decode | Current decode | Previous lookup | Current lookup |
|---|---:|---:|---:|---:|
| Node 20.20.2 | 2.389 | 2.619 | 0.368 | 0.082 |
| Node 24.14.1 | 1.723 | 1.787 | 0.342 | 0.075 |
| Native OCaml | — | 1.006 | — | 0.022 |

Reproduce from the repository root with `node ocaml/js/bench-zoneinfo.mjs /path/to/previous/dist` and `dune exec ocaml/bench/time_bench.exe -- tzifDecode tzifLookup`. The full Time entry is 14,780 minified / 6,664 gzip bytes. Importing only the TZif decoder costs 6,906 / 2,985 bytes.

## Verification boundary

| Time functionality | What Lean checks | Additional evidence or open obligation |
|---|---|---|
| Calendar and clock | Calendar cycles, noon conversion and rational date inverse, reform, signed day split, clock decomposition | Finite binary64 clock bounds and midnight ownership are proved under the stated rounding hypotheses. Exceptional inputs and adapter behavior are exercised on both targets. [Calendar audit](Calendar.md) |
| ΔT and scales | Model coefficients, offset evaluation bounds, inversion, month-specified offset cancellation and centered rate identity | Branch selection and operation order have executable audits. The model's observational error is measured separately. [ΔT audit](DeltaT.md) |
| Sidereal time and unit conversions | Polynomial identity and bounded circular error, hour/degree and century identities, shifted angle reduction | The kernel theorem has a JD domain. Legacy angle rounding and the public wrappers have parity tests. |
| Local date and zones | Proleptic day origin, single-transition boundary algorithm, sorted transition lookup, Gregorian year recovery and POSIX month/week index | Lean checks signed words, byte-block lengths, rounded transition ownership, ordinal rules and chronological season selection. Malformed-file rejection is tested against both compiled parsers. Translation from each parser branch to the model, host ICU and arbitrary callbacks are outside the mechanized proof. |
| Validation and diagnostics | Gregorian leap cycle, day ≤ 28 shortcut, decimal rounding and layout, six-place ties, and diagnostic order | Native decimal conversion relies on the system decimal primitives. Field strings, dynamic JS inputs and compiler output have executable parity tests. |
| Packaging and runtime | Mathematical operation graphs are independent of the output language | The project tests both compiled targets. It has no mechanically verified OCaml/Melange-to-Lean translation. |

A successful Lean build checks the listed theorems under their stated hypotheses. A test count or an export with a nearby theorem cannot establish complete public-API verification.
