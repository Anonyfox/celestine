"""Score public lunar directions against stratified, held-out Skyfield/DE440 epochs.

Generate a local reference archive once, then score as many published ESM builds
as needed without reloading DE440. The archive is intentionally not shipped.
"""
import argparse
from contextlib import closing
from hashlib import file_digest
from pathlib import Path
import subprocess
import json

import numpy as np
from skyfield.api import load, load_file, wgs84
from skyfield.constants import ASEC2RAD
from skyfield.framelib import mean_equator_and_equinox_of_date
from skyfield.functions import mxv, rot_x, to_spherical
from skyfield.nutationlib import mean_obliquity

from fixtures import SHA256

SITES = [
    ("Greenwich", 51.4779, -0.0015, 46),
    ("Atacama", -23.029, -67.755, 5050),
    ("equator", 0, 118, 45),
    ("Arctic", 88.8989, 130.7108, 0),
    ("Antarctic", -86.85, 43, 2200),
    ("South Pole", -90, -73, 2835),
]
RAD = np.pi / 180


def reference(kernel, output, strata, seed):
    with kernel.open("rb") as f:
        assert file_digest(f, "sha256").hexdigest() == SHA256, "Unexpected DE440 kernel"
    ts = load.timescale(builtin=True)
    years = np.arange(1800, 2201)
    edges = ts.tt(years, 1, 1).tt
    fractions = (np.arange(strata) + np.random.Generator(
        np.random.PCG64(seed)).random((len(years) - 1, strata))) / strata
    tt = (edges[:-1, None] + np.diff(edges)[:, None] * fractions).ravel()
    geo = np.empty((len(tt), 3))
    ut = np.empty_like(tt)
    topo = np.empty((len(tt), len(SITES), 4))
    with closing(load_file(str(kernel))) as eph:
        earth, moon = eph["earth"], eph["moon"]
        sites = [earth + wgs84.latlon(lat, lon, elevation_m=h) for _, lat, lon, h in SITES]
        for offset in range(0, len(tt), 256):
            section = slice(offset, offset + 256)
            t = ts.tt_jd(tt[section])
            ut[section] = t.ut1
            for j, site in enumerate(sites):
                p = site.at(t).observe(moon).apparent()
                ra, dec, _ = p.radec(epoch="date")
                alt, az, _ = p.altaz()
                topo[section, j] = np.column_stack((ra.hours * 15, dec.degrees, az.degrees, alt.degrees))
            g = earth.at(t).observe(moon).apparent()
            # ICRF -> mean equator of date, then rotate by the mean obliquity.
            # Both axes use the same epoch and the ICRS frame bias is included.
            xyz = g.frame_xyz(mean_equator_and_equinox_of_date).au
            _, lat, lon = to_spherical(mxv(rot_x(-mean_obliquity(t.tdb) * ASEC2RAD), xyz))
            # The public lunar range is the simultaneous geometric range.
            distance = (moon - earth).at(t).distance().au
            geo[section] = np.column_stack((lon / RAD, lat / RAD, distance))
    np.savez_compressed(output, tt=tt, ut=ut, geo=geo, topo=topo, sites=np.array(SITES),
                        de440=SHA256, seed=seed, strata=strata)


def direction_error(a, b):
    # Great-circle separation, stable near coincidence and near a spherical pole.
    def unit(angles):
        lon, lat = np.moveaxis(angles * RAD, -1, 0)
        return np.stack((np.cos(lat) * np.cos(lon), np.cos(lat) * np.sin(lon), np.sin(lat)), axis=-1)
    u, v = unit(a), unit(b)
    return np.arctan2(np.linalg.norm(np.cross(u, v), axis=-1), np.sum(u * v, axis=-1)) / ASEC2RAD


def subset(archive, output):
    with np.load(archive) as ref:
        if str(ref["de440"]) != SHA256 or int(ref["seed"]) != 9183729 or int(ref["strata"]) != 24:
            raise ValueError("Use the standard 24-strata, seed 9183729 reference archive")
        # Choose the middle epoch of 24 equal blocks before evaluating a model.
        # Rotate the six observers so every site occurs once per century.
        rows = []
        for i in range(24):
            epoch = (2 * i + 1) * len(ref["tt"]) // 48
            site = i % len(SITES)
            rows.append([float(ref["tt"][epoch]), float(ref["ut"][epoch]), site,
                         *ref["topo"][epoch, site].tolist()])
    fixture = {
        "source": "JPL DE440, Skyfield 1.54, apparent topocentric directions of date",
        "kernelSha256": SHA256,
        "columns": ["tt", "ut1", "site", "rightAscension", "declination", "azimuth", "altitude"],
        "sites": [{"name": name, "latitude": lat, "longitude": lon, "elevation": h}
                  for name, lat, lon, h in SITES],
        "rows": rows,
    }
    output.write_text(json.dumps(fixture, separators=(",", ":"), allow_nan=False) + "\n")


def public_positions(dist, tt, ut, sites):
    query = {"tt": list(tt), "ut": list(ut), "sites": sites}
    worker = Path(__file__).with_name("lunar_holdout.mjs")
    result = subprocess.run(["node", str(worker), str(dist.resolve())], input=json.dumps(query),
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


def shoulder(kernel, dist):
    """Project one model input at a time through the independent Skyfield frame."""
    with kernel.open("rb") as f:
        assert file_digest(f, "sha256").hexdigest() == SHA256, "Unexpected DE440 kernel"
    fixtures = Path(__file__).resolve().parents[2] / "test/horizon/de440-events.json"
    case = next(c for c in json.loads(fixtures.read_text())["cases"] if c["id"] == "arctic-lunar-shoulder")
    epochs = [e["jd"] for e in case["events"]]
    times = load.timescale(builtin=True).tt_jd(np.asarray(epochs))
    observer = case["observer"]
    site = wgs84.latlon(observer["latitude"], observer["longitude"], elevation_m=observer["elevation"])
    model = public_positions(dist, epochs, times.ut1, [observer])
    print("TT JD, signed altitude contributions (arcseconds)")
    print("epoch longitude latitude geometric-range UT1 other total")
    with closing(load_file(str(kernel))) as eph:
        earth, moon = eph["earth"], eph["moon"]
        for i, t in enumerate(times):
            rotation = site.rotation_at(t)
            ecliptic = rot_x(-mean_obliquity(t.tdb) * ASEC2RAD) @ mean_equator_and_equinox_of_date.rotation_at(t)
            apparent = earth.at(t).observe(moon).apparent()
            _, b, l = to_spherical(ecliptic @ apparent.xyz.au)
            site_xyz = site.at(t).xyz.au

            def altitude(lon, lat, radius):
                lon, lat = np.deg2rad([lon, lat])
                xyz = radius * np.array([np.cos(lat)*np.cos(lon), np.cos(lat)*np.sin(lon), np.sin(lat)])
                return to_spherical(rotation @ (ecliptic.T @ xyz - site_xyz))[1] / RAD

            lon, lat, radius = model["geo"][i]
            ref_range = (moon - earth).at(t).distance().au
            steps = [altitude(lon, lat, radius), altitude(l/RAD, lat, radius),
                     altitude(l/RAD, b/RAD, radius), altitude(l/RAD, b/RAD, ref_range)]
            components = list(-np.diff(steps) * 3600)
            _, _, _, matched_alt, _, public_alt = model["topo"][i][0]
            components.append((public_alt - matched_alt) * 3600)
            ref_alt = (earth + site).at(t).observe(moon).apparent().altaz()[0].degrees
            total = (public_alt - ref_alt) * 3600
            print(f"{t.tt:.9f}", *(f"{x:+.6f}" for x in [*components, total-sum(components), total]))


def score(archive, dist):
    ref = np.load(archive)
    assert str(ref["de440"]) == SHA256
    assert np.array_equal(ref["sites"], np.array(SITES))
    tt, ut, geo, topo = (ref[k] for k in ("tt", "ut", "geo", "topo"))
    sites = [{"latitude": lat, "longitude": lon, "elevation": h} for _, lat, lon, h in SITES]
    p = public_positions(dist, tt, ut, sites)
    model_geo, model_topo = np.asarray(p["geo"]), np.asarray(p["topo"])
    print("TT range 1800-01-01 through 2200-01-01 (end excluded),", len(tt), "epochs,",
          len(tt)*len(SITES), "topocentric directions, seed", ref["seed"])
    print("quantity count median p95 rms max worst-TT worst-site")
    def report(name, errors, site_names=None, epochs=tt):
        idx = np.unravel_index(np.argmax(errors), errors.shape)
        median, p95 = np.percentile(errors, [50, 95])
        print(name, errors.size, *(f"{v:.6f}" for v in (median, p95, np.sqrt(np.mean(errors**2)), errors[idx])),
              f"{epochs[idx[0]]:.9f}", site_names[idx[1]] if site_names else "-")
    report("geo-vector-arcsec", direction_error(model_geo[:, :2], geo[:, :2]))
    report("geo-longitude-arcsec", np.abs((model_geo[:, 0] - geo[:, 0] + 180) % 360 - 180) * 3600)
    report("geo-latitude-arcsec", np.abs(model_geo[:, 1] - geo[:, 1]) * 3600)
    report("geo-range-km", np.abs(model_geo[:, 2] - geo[:, 2]) * 149597870.7)
    for name, sl, rs in [("equatorial", slice(0, 2), slice(0, 2)), ("horizontal", slice(2, 4), slice(2, 4)),
                         ("horizontal-public-TT", slice(4, 6), slice(2, 4))]:
        error = direction_error(model_topo[:, :, sl], topo[:, :, rs])
        for group, part in [("all", slice(None)), ("ordinary", slice(0, 3)), ("polar", slice(3, None))]:
            report(name + "-" + group + "-arcsec", error[:, part], [s[0] for s in SITES[part]])
    for tag, idx in [("common-UT1", 3), ("public-TT", 5)]:
        report("altitude-" + tag + "-arcsec", np.abs(model_topo[:, :, idx] - topo[:, :, 3]) * 3600,
               [site[0] for site in SITES])
    ut_error = np.abs(np.asarray(p["ut"]) - ut) * 86400
    report("TT-to-UT1-seconds", ut_error)
    # Include the observed Earth-rotation era separately from extrapolated UT1.
    modern = (tt >= 2441317.5) & (tt < 2459215.5)  # 1972-01-01 to 2021-01-01 TT
    report("TT-to-UT1-1972-2020-seconds", ut_error[modern], epochs=tt[modern])
    error = direction_error(model_topo[modern, :, 4:6], topo[modern, :, 2:4])
    report("horizontal-public-TT-1972-2020-arcsec", error, [s[0] for s in SITES], tt[modern])


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    modes = cli.add_subparsers(dest="mode", required=True)
    gen = modes.add_parser("generate")
    gen.add_argument("kernel", type=Path)
    gen.add_argument("archive", type=Path)
    gen.add_argument("--strata", type=int, default=24)
    gen.add_argument("--seed", type=int, default=9183729)
    check = modes.add_parser("score")
    check.add_argument("archive", type=Path)
    check.add_argument("dist", type=Path)
    diag = modes.add_parser("shoulder")
    diag.add_argument("kernel", type=Path)
    diag.add_argument("dist", type=Path)
    sample = modes.add_parser("subset")
    sample.add_argument("archive", type=Path)
    sample.add_argument("output", type=Path)
    args = cli.parse_args()
    if args.mode == "generate":
        reference(args.kernel, args.archive, args.strata, args.seed)
    elif args.mode == "shoulder":
        shoulder(args.kernel, args.dist)
    elif args.mode == "subset":
        subset(args.archive, args.output)
    else:
        score(args.archive, args.dist)
