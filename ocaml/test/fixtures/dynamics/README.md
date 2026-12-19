# Dynamics reference data (module 3 exam)

Test-only; never shipped or read by the engine or the generators.

`node scripts/fixtures/fetch-dynamics-grid.mjs` writes one file per body, `<name>.tsv`. Each file is a JPL Horizons API table:

- barycentric ICRF geometric positions in AU, TDB;
- every 137 days, an interval irregular relative to the orbital periods;
- over 1000–3000 CE, or over the body's available span where Horizons has less.

`ocaml/test/dynamics` measures the oracle's model error against this grid.
