# Pluto orbital coefficients

The rewrite retains all 43 Meeus harmonics. Four fitted harmonics, the origins,
and the longitude rate use 4,096 uniformly spaced heliocentric Pluto-system
barycentre vectors from the DE440 kernel. Two Chebyshev tables extend the
original model on either side. Each uses 192 additional training nodes with
its existing degree and taper. No Horizons observer samples, chart births,
or ingress dates enter the fit.

Regenerate the four OCaml sources using the command below. Supply
`--kernel /path/to/de440.bsp` when the DE440 kernel is outside
`.cache/mercury-sextiles`. The generator verifies the kernel's SHA-256.
`--output DIRECTORY` writes into an independent directory for comparison.

```sh
uv run --with numpy==2.5.5 --with jplephem==2.24 ocaml/gen/pluto/fit.py
```

After `npm --prefix ocaml/js run build`, run
`uv run --with pyerfa ocaml/gen/progressions/audit-returns.py` for the
fresh Horizons observer check. Use `node ocaml/js/audit-accuracy.mjs` for the
irregular Horizons samples and `node ocaml/js/size-ephemeris.mjs` for the
published import size.

| Maximum over 91 Pluto catalog epochs | Previous rewrite | DE440 refit |
|---|---:|---:|
| Mean longitude | 3.161873″ | 0.212600″ |
| Mean latitude | 0.349897″ | 0.132849″ |
| True longitude | 3.287368″ | 0.297209″ |
| True latitude | 0.348457″ | 0.133929″ |
| Range | 50,133.4 km | 2,651.1 km |
| Ingress rate, 24 brackets | 0.073141″/day | 0.073163″/day |
| Station rate, 32 mean/true epochs | 0.073999″/day | 0.073751″/day |

At JD 2475842.273605928 TT the original slow retrograde ingress falls
11,692.884 symbolic seconds after the fresh mean-frame Horizons crossing.
The refit reduces this to 380.739 seconds, or 1.61 secondary target
days. Mean longitude at the stored epoch differs from Horizons by 2.017832″
and 0.065330″ respectively. Small errors still produce long target-time
offsets at this low speed. The fixture interpolation itself is 14.911
symbolic seconds early.

The independent acceptance checks compare apparent Pluto-centre observer
coordinates (999) with both the JS and native runtimes. The fit targets
heliocentric system-barycentre vectors (9). These distinct physical points,
the Earth model and apparent corrections all contribute to the remaining
error. The refit changes extrapolations outside the calibrated date range,
where this model has no precision guarantee.
