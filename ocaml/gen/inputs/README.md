# Irreducible inputs used by generators and oracles

Only physical constants, epoch states, and measurements of processes no equation in the engine can
produce (AGENTS.md, stage P).

| File | What | Source | License |
|---|---|---|---|
| `usno_delta_t.tsv` | ΔT 1657–2026 (USNO historic + monthly), JD×8 and ΔT×10⁴ | maia.usno.navy.mil ser7, converted by `scripts/fixtures/delta-t-record.mjs` (sha256 of the raw files in the header) | US Government work |
| `epoch_states.tsv` | DE440 GM (27 massive bodies) and one barycentric ICRF state per body at JD 2451545.0 TDB (module 3 initial conditions) | naif.jpl.nasa.gov `gm_de440.tpc` (sha256 in header) and the JPL Horizons API (DE441, JPL small-body solutions), `scripts/fixtures/fetch-dynamics-inputs.mjs` | NASA/JPL public data |
| `smh2016_table_s15.txt` | ΔT −720…2016: spline through timed and untimed eclipse and occultation observations, verbatim | Stephenson, Morrison & Hohenkerk 2016, Proc. R. Soc. A 472:20160404, electronic supplementary material, figshare doi:10.6084/m9.figshare.4290866 (`rspa20160404_si_002.zip`, sha256 ae44da13701d36e4e449991c59391af5b0ab60d5068cc70f99ab6d24816fb860) | CC BY 4.0 |

How they combine is fixed in `ocaml/gen/decimate.ml`, not chosen from results. Annual samples of the
SMH spline from 1000.0 are used until the first USNO epoch where the two agree within that era's
precision target (1660.5, 0.56 s). The USNO record is used from there on.

The same supplement holds the underlying observations (Tables S01–S14: Babylonian, Chinese, Greek
and Arab timed eclipses, untimed eclipses). With the engine's own Moon (module 6) these become an
independent exam for ΔT before 1657: predicted against observed eclipse timings.
