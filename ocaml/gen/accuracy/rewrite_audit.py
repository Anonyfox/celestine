"""Off-grid checks for the rewrite. See ocaml/REWRITE-AUDIT.md for sources and reproduction.
Raw reference responses are cached by URL, outside the shipped package.
"""

import csv
import hashlib
import json
import re
import subprocess
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlencode

import erfa
import numpy as np

cache = Path(".cache/rewrite-audit")
cache.mkdir(parents=True, exist_ok=True)
dist = Path("ocaml/js/dist").resolve()


def fetch(url):
    path = cache / hashlib.sha256(url.encode()).hexdigest()
    if not path.exists():
        data = subprocess.check_output(
            ["curl", "-fsSL", "--retry", "2", "--max-time", "60", url]
        )
        path.write_bytes(data)
    return path.read_text()


def node(module, expr, data):
    script = f"import * as m from {json.dumps((dist / (module + '.js')).as_uri())}; import fs from 'node:fs'; const rows=JSON.parse(fs.readFileSync(0)); console.log(JSON.stringify({expr}));"
    return json.loads(
        subprocess.check_output(
            ["node", "--input-type=module", "-e", script],
            input=json.dumps(data),
            text=True,
        )
    )


def horizons(body, id, times):
    obs = body in ("Jupiter", "Saturn")
    epochs = (
        times
        if obs
        else times
        + (
            0.001658 * np.sin(np.radians(357.53 + 0.9856003 * (times - 2451545)))
            + 0.000014 * np.sin(2 * np.radians(357.53 + 0.9856003 * (times - 2451545)))
        )
        / 86400
    )
    params = dict(
        COMMAND=id,
        CENTER="500@399",
        EPHEM_TYPE="OBSERVER" if obs else "VECTORS",
        TLIST="\n".join(f"{d:.9f}" for d in epochs),
        TLIST_TYPE="JD",
        TIME_TYPE="TT" if obs else "TDB",
        REF_SYSTEM="ICRF",
        CSV_FORMAT="YES",
        OBJ_DATA="NO",
    )
    params.update(
        dict(
            QUANTITIES="45",
            ANG_FORMAT="DEG",
            CAL_FORMAT="JD",
            APPARENT="AIRLESS",
            EXTRA_PREC="YES",
        )
        if obs
        else dict(REF_PLANE="FRAME", VEC_CORR="LT+S", VEC_TABLE="1", OUT_UNITS="AU-D")
    )
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?format=json&" + urlencode(
        {k: f"'{v}'" for k, v in params.items()}
    )
    result = json.loads(fetch(url))["result"]
    if "$$SOE" not in result:
        raise RuntimeError(result[-600:])
    rows = list(
        csv.reader(result.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines())
    )
    assert len(rows) == len(times)
    assert np.max(abs(np.array([float(r[0]) for r in rows]) - epochs)) < 2e-8
    if obs:
        ra, dec = np.radians(np.array([[float(r[3]), float(r[4])] for r in rows])).T
        xyz = np.stack(
            [np.cos(ra) * np.cos(dec), np.sin(ra) * np.cos(dec), np.sin(dec)], axis=1
        )
    else:
        xyz = np.array([[float(x) for x in r[2:5]] for r in rows])
    j = times - 2451545
    x, y, z = np.einsum("tij,tj->ti", erfa.pmat76(2451545, j), xyz).T
    e = erfa.obl80(2451545, j)
    y, z = y * np.cos(e) + z * np.sin(e), z * np.cos(e) - y * np.sin(e)
    return np.degrees(np.array([np.arctan2(y, x), np.arctan2(z, np.hypot(x, y))])).T


def planets():
    rng = np.random.default_rng(8149327)
    dates = 2378497 + (np.arange(48) + rng.random(48)) * (2524594 - 2378497) / 48
    edges = np.array([2378497 - 0.01, 2378497 + 0.01, 2524594 - 0.01, 2524594 + 0.01])
    bodies = dict(
        Sun="10",
        Moon="301",
        Mercury="199",
        Venus="299",
        Mars="499",
        Jupiter="599",
        Saturn="699",
        Uranus="799",
        Neptune="899",
        Pluto="999",
        Ceres="1;",
        Pallas="2;",
        Juno="3;",
        Vesta="4;",
        Chiron="2060;",
    )
    for body, id in bodies.items():

        def errors(t):
            ref = horizons(body, id, t)
            pos = node(
                "ephemeris",
                "rows.map(([t,b])=>{const p=m.getPosition(b,t);return [p.longitude,p.latitude]})",
                [[x, body] for x in t],
            )
            return ((np.array(pos) - ref + 180) % 360 - 180) * 3600

        d = errors(dates)
        print(
            body,
            "longitude RMS/max, latitude max (arcsec)",
            np.sqrt(np.mean(d[:, 0] ** 2)),
            max(abs(d[:, 0])),
            max(abs(d[:, 1])),
            flush=True,
        )
        if body == "Mercury":
            print(
                "Mercury unaligned RMS/max",
                np.sqrt(np.mean((d[:, 0] + 0.08066031) ** 2)),
                max(abs(d[:, 0] + 0.08066031)),
                flush=True,
            )
        if body in ("Ceres", "Pallas", "Juno", "Vesta", "Chiron"):
            print(body, "edge longitude residuals", errors(edges)[:, 0], flush=True)


def eclipses():
    start, end = 2415385.5, 2451910.5  # Jan 1, 1901 through Jan 1, 2001
    actual = node("events", "m.findEclipses(...rows)", [start, end])
    for kind, code in [("Solar", "SE"), ("Lunar", "LE")]:
        html = fetch(f"https://eclipse.gsfc.nasa.gov/{code}cat5/{code}1901-2000.html")
        refs = []
        for line in re.sub("<[^>]+>", "", html).splitlines():
            words = line.split()
            if not re.match(r"^\d{5}\s+19\d\d\s|^\d{5}\s+2000\s", line.strip()):
                continue
            dt = datetime.strptime(" ".join(words[1:5]), "%Y %b %d %H:%M:%S").replace(
                tzinfo=timezone.utc
            )
            jd = 2440587.5 + dt.timestamp() / 86400
            typ = words[8][0]
            gamma_col = 10
            refs.append(
                (
                    jd,
                    dict(
                        A="annular", H="hybrid", T="total", P="partial", N="penumbral"
                    )[typ],
                    float(words[gamma_col]),
                    float(words[gamma_col + 1 + (kind == "Lunar" and typ != "N")]),
                )
            )
        pred = [a for a in actual if a["kind"] == kind]
        pairs = []
        for jd, typ, gamma, mag in refs:
            match = [a for a in pred if abs(a["jd"] - jd) < 0.1]
            if match:
                (a,) = match
                if a["classification"] != typ:
                    print("classification difference", jd, typ, a, flush=True)
                pairs.append(
                    [
                        jd,
                        typ == a["classification"],
                        (a["jd"] - jd) * 86400,
                        a["gamma"] - gamma,
                        a["magnitude"] - mag,
                    ]
                )
        assert len(refs) == (228 if kind == "Solar" else 229)
        print(
            kind,
            "reference/predicted/matched/classified",
            len(refs),
            len(pred),
            len(pairs),
            sum(p[1] for p in pairs),
        )
        for col in (2, 3, 4):
            worst = max(pairs, key=lambda p: abs(p[col]))
            print(
                "column",
                col,
                "abs p95/max",
                np.percentile([abs(p[col]) for p in pairs], 95),
                abs(worst[col]),
                "epoch",
                worst[0],
            )


def rates():
    rng = np.random.default_rng(692713)
    centers = 2378500 + (np.arange(12) + rng.random(12)) * 146090 / 12
    h = 0.005
    times = np.stack([centers - h, centers + h], axis=1).ravel()
    for body, id in dict(
        Mercury="199",
        Mars="499",
        Jupiter="599",
        Saturn="699",
        Neptune="899",
        Pluto="999",
        Chiron="2060;",
    ).items():
        ref = horizons(body, id, times)[:, 0].reshape(-1, 2)
        speeds = ((ref[:, 1] - ref[:, 0] + 180) % 360 - 180) / (
            times[1::2] - times[::2]
        )
        actual = node(
            "ephemeris",
            "rows.map(([t,b])=>m.getPosition(b,t).longitudeSpeed)",
            [[t, body] for t in centers],
        )
        print(
            body,
            "maximum speed error (arcsec/day)",
            max(abs((actual - speeds) * 3600)),
            flush=True,
        )


def fallback():
    # Keep both windows well clear of the one-year transition as well as
    # the 8192-date geometric calibration grid. Subtract the shipped
    # correction algebraically to test its value in the actual fallback.
    for sign in (-1, 1):
        times = np.sort(
            2451545 + sign * 365.25 * (201.3 + (np.arange(20) + 0.712) * 0.4)
        )
        for body, id in [("Jupiter", "599"), ("Saturn", "699")]:
            ref = horizons(body, id, times)[:, 0]
            lon = node(
                "ephemeris",
                "rows.map(([t,b])=>m.getPosition(b,t).longitude)",
                [[t, body] for t in times],
            )
            residual = ((lon - ref + 180) % 360 - 180) * 3600
            correction = -0.20738301 - 0.1711276 * sign * 2
            without = residual - correction
            print(
                body,
                sign,
                "longitude RMS/max with vs without rotation",
                np.sqrt(np.mean(residual**2)),
                max(abs(residual)),
                np.sqrt(np.mean(without**2)),
                max(abs(without)),
                flush=True,
            )


def civil():
    from skyfield.api import load

    ts = load.timescale()
    times = np.linspace(2441714.9, 2460310.1, 1301) + 0.19
    ref = ts.ut1_jd(times).delta_t
    actual = node("time", "rows.map(t=>m.deltaTAt(t))", times.tolist())
    d = actual - ref
    print(
        "Delta T vs Skyfield bundled Earth-rotation data, 1973–2023 RMS/max seconds",
        np.sqrt(np.mean(d * d)),
        max(abs(d)),
    )


def houses():
    import swisseph as swe

    rng = np.random.default_rng(213087)
    systems = {
        "equal": b"A",
        "whole-sign": b"W",
        "placidus": b"P",
        "regiomontanus": b"R",
        "campanus": b"C",
        "koch": b"K",
        "porphyry": b"O",
    }
    frames = [
        (rng.uniform(0, 360), rng.uniform(-65, 65), rng.uniform(23.41, 23.47))
        for _ in range(128)
    ]
    frames += [
        (
            rng.uniform(0, 360),
            (-1) ** i * rng.uniform(67, 89),
            rng.uniform(23.41, 23.47),
        )
        for i in range(32)
    ]
    for name, code in systems.items():
        result = node(
            "houses",
            "rows.map(row=>m.housesFromSidereal(...row).cusps)",
            [[*frame, name] for frame in frames],
        )
        refs = []
        for a, p, e in frames:
            polar = name in ("koch", "placidus") and abs(p) >= 90 - e
            refs.append(swe.houses_armc(a, p, e, b"O" if polar else code)[0])
        print(
            name,
            "max cusp error vs Swiss (arcsec)",
            np.max(np.abs((np.array(result) - refs + 180) % 360 - 180)) * 3600,
        )
    # Independent classification for the marginal 1986 solar event.
    flags, times = swe.sol_eclipse_when_glob(2446705, swe.FLG_MOSEPH)
    print(
        "Swiss global eclipse flags",
        flags,
        "hybrid",
        bool(flags & swe.ECL_ANNULAR_TOTAL),
        "annular",
        bool(flags & swe.ECL_ANNULAR),
        "UT",
        times[0],
    )


def shadow():
    # Intersect the central shadow axis with the terrestrial ellipsoid at
    # every second. Use shipped positions to separate classification logic
    # from differences between the lunar/solar ephemerides.
    greatest = 2446707.296004833
    offsets = np.arange(-1200, 1201)
    times = greatest + offsets / 86400
    positions = node(
        "ephemeris",
        "rows.map(t=>['Moon','Sun'].map(b=>{const p=m.getPosition(b,t,{includeSpeed:false});return [p.longitude,p.latitude,p.distance]}))",
        times.tolist(),
    )
    eps = erfa.obl80(2451545, times - 2451545)
    vectors = []
    for lon, lat, r in np.array(positions).transpose(1, 2, 0):
        lon, lat = np.radians(lon), np.radians(lat)
        x, y, z = np.cos(lat) * np.cos(lon), np.cos(lat) * np.sin(lon), np.sin(lat)
        vectors.append(
            np.stack(
                [
                    x,
                    y * np.cos(eps) - z * np.sin(eps),
                    y * np.sin(eps) + z * np.cos(eps),
                ],
                axis=1,
            )
            * r[:, None]
            * (149597870.7 / 6378.137)
        )
    m, sun = vectors
    d = sun - m
    length = np.linalg.norm(d, axis=1)
    u = d / length[:, None]
    depth = (m * u).sum(axis=1)
    p = m - u * depth[:, None]
    metric = np.array([1.0, 1.0, (1.0 - 1.0 / 298.257) ** -2])
    a = (u * u * metric).sum(axis=1)
    b = (u * p * metric).sum(axis=1)
    c = (p * p * metric).sum(axis=1) - 1
    discr = b * b - a * c
    mask = discr >= 0
    z = (-b[mask] + np.sqrt(discr[mask])) / a[mask]
    k = 0.272281
    tangent = (696000 / 6378.137 - k) / np.sqrt(
        length[mask] ** 2 - (696000 / 6378.137 - k) ** 2
    )
    width = (
        ((depth[mask] - z) * tangent - k * np.sqrt(1 + tangent**2)) * 6378.137 * 1000
    )
    print(
        "1986 signed inner shadow radius in metres, greatest/min/max",
        width[offsets[mask] == 0][0],
        min(width),
        max(width),
        "seconds to minimum",
        offsets[mask][np.argmin(width)],
    )


def pluto():
    # Compare the same harmonic model with and without its two secular
    # extensions. Match the training target: heliocentric system barycentre.
    from jplephem.spk import SPK

    lib = Path("ocaml/lib")
    kernel = Path(".cache/mercury-sextiles/de440.bsp")
    with kernel.open("rb") as f:
        assert (
            hashlib.file_digest(f, "sha256").hexdigest()
            == "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5"
        )
    terms = np.array(
        [
            list(map(float, row.split(",")))
            for row in re.findall(
                r"^  \(([-.0-9, ]+)\);", (lib / "pluto_terms.ml").read_text(), re.M
            )
        ]
    )
    assert terms.shape == (43, 9)
    text = (lib / "pluto_model.ml").read_text()
    match = re.search(r"lon = \(([0-9.]+) \+\. \(([0-9.]+) \*\. t", text)
    origin, rate = map(float, match.groups())
    rng = np.random.default_rng(349861)
    with SPK.open(str(kernel)) as sp:
        for name, lo, hi, mid, half, left, right in [
            ("history", 2378497, 2409542, 2393110, 16436, 1826.25, 365.25),
            ("future", 2488069, 2524594, 2507245, 19176, 365.25, 1826.25),
        ]:
            j = lo + (hi - lo) * (np.arange(2048) + rng.random(2048)) / 2048
            t = (j - 2451545) / 36525
            x, y, z = sp[0, 9].compute(j) - sp[0, 10].compute(j)
            eps = np.radians(84381.448 / 3600)
            ref = np.degrees(np.arctan2(y * np.cos(eps) + z * np.sin(eps), x))
            phase = np.radians(
                np.stack(
                    [34.35 + 3034.9057 * t, 50.08 + 1222.1138 * t, 238.96 + 144.96 * t],
                    axis=1,
                )
                @ terms[:, :3].T
            )
            lon = (
                origin
                + rate * t
                + (np.sin(phase) @ terms[:, 3] + np.cos(phase) @ terms[:, 4]) / 1e6
            )
            w = np.minimum(
                1, np.minimum((j - (mid - half)) / left, ((mid + half) - j) / right)
            )
            w = w * w * (3 - 2 * w)
            coeff = re.search(
                r"let longitude = \[\|(.*?)\|\]", (lib / f"pluto_{name}.ml").read_text()
            )[1]
            patch = (
                0.005
                / 3600
                * w
                * np.polynomial.chebyshev.chebval(
                    (j - mid) / half, [float(v) for v in coeff.split(";")]
                )
            )

            def score(v):
                d = ((v - ref + 180) % 360 - 180) * 3600
                return float(np.sqrt((d * d).mean())), float(max(abs(d)))

            print(
                "Pluto",
                name,
                "longitude RMS/max arcsec, without and with taper",
                score(lon),
                score(lon + patch),
            )


if __name__ == "__main__":
    import sys

    for task in sys.argv[1:] or [
        "planets",
        "rates",
        "fallback",
        "eclipses",
        "houses",
        "civil",
        "shadow",
    ]:
        {
            "planets": planets,
            "eclipses": eclipses,
            "rates": rates,
            "fallback": fallback,
            "civil": civil,
            "houses": houses,
            "shadow": shadow,
            "pluto": pluto,
        }[task]()
