# Transit reference data

Test-only; never shipped.

`horizons-shadows.json` is copied verbatim from main's `src/events/__fixtures__/`. Provenance and method are in `../events/MAIN-README.md` (main's README, copied verbatim), section "Retrograde shadows".

The fixture holds ten retrograde periods from 2025–2027. For each period:

- the stations, from quartic fits to Horizons quantity 31 in the true equinox of date, TT;
- the pre-shadow and post-shadow crossings, by linear interpolation between bracketing Horizons samples.
