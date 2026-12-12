# Topocentric horizon reference

The 17 cases in `de440-events.json` contain 31 crossings and passages. The generator uses the [JPL DE440 planetary ephemeris](https://ssd.jpl.nasa.gov/ftp/eph/planets/bsp/de440.bsp) and [Skyfield](https://rhodesmill.org/skyfield/positions.html) independently of both Celestine implementations.

Each observer has WGS84 geodetic latitude, east-positive longitude and ellipsoidal elevation in metres. Skyfield computes the apparent topocentric direction including light time, aberration and deflection. Altitude is unrefracted and measured from the local tangent plane. Observer elevation affects parallax. The `sunrise` and `moonrise` definitions use a centre-altitude threshold of −34 arcminutes minus the instantaneous apparent semidiameter, with nominal radii 695,700 km and 1,737.4 km. Civil, nautical and astronomical twilight use the Sun’s centre at −6°, −12° and −18°.

Roots are bracketed on an independent one-minute mesh and refined by bisection. Upper and lower passages cross signed west-positive apparent hour angle 0° and 180° respectively. The file records TT and UT1 independently using Skyfield’s bundled time-scale tables. A three-way distinction matters at grazing incidence. The DE440 fixture gives a real pair 6.34 minutes apart. The JS tests derive an exact tangent level from the running model’s own altitude maximum or minimum, and test the neighboring two-crossing and no-crossing cases. Small angular model differences can change the number of roots at another ephemeris’s exact tangent.

With a local DE440 kernel, reproduce the file with the following command.

```sh
uv run --python 3.13 --with skyfield==1.54 --with numpy==2.4.4 --with jplephem==2.24 \
  python ocaml/gen/horizon/fixtures.py /path/to/de440.bsp
```

The generator checks the kernel’s SHA-256 before using it. The fixture includes the meridian crossing spanning UT1 midnight at longitude 180°, seasonal polar rise at latitude +90°, and year-2000 high-latitude grazing sunset/sunrise pair.

On 2006-01-04 at 88.8989° N, the Moon crosses −8.7263° three times in about 71 minutes. Its changing declination nearly cancels the diurnal motion. The preceding rewrite missed the three times by +99.24, −212.51 and +113.33 seconds. The corrected lunar model differs by −12.24, +28.48 and −16.39 seconds. At the middle DE440 root the signed altitude difference fell from −0.21828″ to +0.02860″. The tests separately bracket the Celestine trajectory at 10-second intervals to check the search itself.

The additional 24 matched-TT/UT1 lunar directions cover six observers over four centuries. The [DE440 study](../../LUNAR-ACCURACY.md) documents how to reproduce them and compare archived builds.

Run `node ocaml/js/audit-horizon-shoulders.mjs` after building the JavaScript package to probe additional polar trajectories. The audit varies longitude, latitude, time and body, and compares the event count and direction with a one-minute sampling of the public altitude.
